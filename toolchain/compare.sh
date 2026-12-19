#!/usr/bin/env bash
# Sends the same requests straight to the demo and through nginx, and prints who answered with what.
# Usage: toolchain/compare.sh DEMO_PORT NGINX_PORT TOKEN
set -euo pipefail

demo=$1
nginx=$2
token=$3
request=$(mktemp)
trap 'rm -f "$request"' EXIT

ask() {
  local reply
  # One write, since a refusal can close the connection before a second.
  printf '%b' "$2" >"$request"
  exec 3<>"/dev/tcp/127.0.0.1/$1"
  cat "$request" >&3 2>/dev/null || true
  reply=$(timeout 2 cat <&3 2>/dev/null | tr -d '\0' || true)
  exec 3>&-
  case $reply in
    '') echo 'no reply' ;;
    *'<center>nginx'*) echo "$(head -1 <<<"$reply" | cut -d' ' -f2) nginx" ;;
    *) echo "$(head -1 <<<"$reply" | cut -d' ' -f2) demo" ;;
  esac
}

compare() {
  printf '%-34s %-12s %s\n' "$1" "$(ask "$demo" "$2")" "$(ask "$nginx" "$2")"
}

repeat() {
  printf "%$1s" '' | tr ' ' "$2"
}

many_headers() {
  for n in $(seq "$1"); do printf 'H%s: x\\r\\n' "$n"; done
}

get='GET / HTTP/1.1\r\nHost: x\r\nConnection: close\r\n'
post='POST /contact HTTP/1.1\r\nHost: x\r\nSec-Fetch-Site: same-origin\r\nConnection: close\r\n'
admin='GET /admin HTTP/1.1\r\nHost: x\r\nConnection: close\r\n'

printf '%-34s %-12s %s\n' request demo 'through nginx'
compare 'plain' "$get\r\n"
compare 'length and chunked' "$post""Content-Length: 3\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"
compare 'chunked' "$post""Transfer-Encoding: chunked\r\n\r\n9\r\nmessage=a\r\n0\r\n\r\n"
compare 'chunked, blank before the colon' "$post""Transfer-Encoding : chunked\r\n\r\n0\r\n\r\n"
compare 'chunked, odd blank in the value' "$post""Transfer-Encoding: \x0bchunked\r\n\r\n0\r\n\r\n"
compare 'identity encoding' "$post""Transfer-Encoding: identity\r\n\r\n"
compare 'the same length twice' "$post""Content-Length: 3\r\nContent-Length: 3\r\n\r\nabc"
compare 'two lengths' "$post""Content-Length: 3\r\nContent-Length: 0\r\n\r\nabc"
compare 'a list of lengths' "$post""Content-Length: 3, 3\r\n\r\nabc"
compare 'a signed length' "$post""Content-Length: +3\r\n\r\nabc"
compare 'bare line feeds' 'GET / HTTP/1.1\nHost: x\nConnection: close\n\n'
compare 'one bare line feed' "$get"'A: x\nB: y\r\n\r\n'
compare 'a folded header' "$get"'A: x\r\n y\r\n\r\n'
compare 'blank before a colon' "$get"'A : x\r\n\r\n'
compare 'a zero byte in a value' "$get"'A: x\x00y\r\n\r\n'
compare 'a carriage return in a value' "$get"'A: x\ry\r\n\r\n'
compare 'a bracket in a name' "$get"'A(: x\r\n\r\n'
compare 'no host' 'GET / HTTP/1.1\r\nConnection: close\r\n\r\n'
compare 'two hosts' "$get"'Host: y\r\n\r\n'
compare 'http 1.0' 'GET / HTTP/1.0\r\nHost: x\r\n\r\n'
compare 'http 2.0 in text' 'GET / HTTP/2.0\r\nHost: x\r\n\r\n'
compare 'a blank in the target' 'GET /posts/a b HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'
compare 'a whole address as the target' 'GET http://x/ HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'
compare 'admin' "$admin""Authorization: Bearer $token\r\n\r\n"
compare 'admin, no credential' "$admin\r\n"
compare 'admin, two credentials' "$admin""Authorization: Bearer $token\r\nAuthorization: x\r\n\r\n"
compare 'admin, through dots' 'GET /posts/../admin HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'
compare 'admin, after two slashes' 'GET //admin HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'
compare 'a long line' "GET /posts/$(repeat 5000 a) HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"
compare 'too many headers' "$get$(many_headers 70)\r\n"
compare 'a long body' "$post""Content-Length: 65537\r\n\r\n"
compare 'half a request' 'GET / HTTP/1.1\r\nHost: x\r\n'
