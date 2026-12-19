"""Removes Rattle's contracts from the crates without IO, and writes what is left as Cargo packages in web/build/rust."""

import re
import shutil
from pathlib import Path

CRATES = ("hash", "http", "router", "html", "kernel", "demo")
PROJECT = Path(__file__).resolve().parent.parent
OUT = PROJECT / "web" / "build" / "rust"

CHARACTER = re.compile(r"'(\\x[0-9a-fA-F]{2}|\\.|[^\\'])'")
CONTRACT = re.compile(r"\b(?:ensures|requires)\b(?:\s+\w+)?\s*\{")
GHOST = re.compile(r"\bghost\s+\w+\s*[:=]\s*\{")
MODEL = re.compile(r"\bimpl(?:<[^>]*>)?\s+Model\s+for\s+\w+\s*\{")
ATTRIBUTE = re.compile(r"#!?\[(?:total|partial|unconfined|targets)(?:\([^\]]*\))?\]\n?")
DERIVE = re.compile(r"#\[derive\(([^)]*)\)\]\n")
MODULE = re.compile(r"^(#\[cfg\(test\)\]\n)?mod (\w+);$", re.MULTILINE)


def literal_end(text, at):
    """Where the comment, string or character that starts here ends, or `at` if none does."""
    if text.startswith("//", at):
        end = text.find("\n", at)
        return len(text) if end < 0 else end
    if text[at] == '"':
        end = at + 1
        while text[end] != '"':
            end += 2 if text[end] == "\\" else 1
        return end + 1
    character = CHARACTER.match(text, at)
    return character.end() if character else at


def block_end(text, at):
    """Where the block that opens here ends."""
    depth = 0
    while True:
        end = literal_end(text, at)
        if end > at:
            at = end
            continue
        depth += {"{": 1, "}": -1}.get(text[at], 0)
        at += 1
        if depth == 0:
            return at


def without_drop(derive):
    kept = [name.strip() for name in derive[1].split(",") if name.strip() != "Drop"]
    return f"#[derive({', '.join(kept)})]\n" if kept else ""


def strip(text):
    kept, at = [], 0
    while at < len(text):
        end = literal_end(text, at)
        if end == at:
            ghost = GHOST.match(text, at)
            block = ghost or CONTRACT.match(text, at) or MODEL.match(text, at)
            if block:
                at = block_end(text, block.end() - 1)
                if ghost and text[at : at + 1] in (",", ";"):
                    at += 1
                continue
            end = at + 1
        kept.append(text[at:end])
        at = end
    text = ATTRIBUTE.sub("", "".join(kept)).replace("use std::marker::Model;\n", "")
    return DERIVE.sub(without_drop, text)


def manifest(crate):
    labels = re.findall(r'"//(\w+)"', (PROJECT / crate / "BUILD.bazel").read_text())
    dependencies = [f'{name} = {{ path = "../{name}" }}' for name in labels if name in CRATES]
    return "\n".join([
        "[package]",
        f'name = "{crate}"',
        'version = "0.0.0"',
        'edition = "2024"',
        "",
        "[lints.rust]",
        'unused_labels = "allow"',
        "",
        "[dependencies]",
        *dependencies,
        "",
    ])


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    for crate in CRATES:
        sources = OUT / crate / "src"
        sources.mkdir(parents=True)
        (OUT / crate / "Cargo.toml").write_text(manifest(crate))
        for path in (PROJECT / crate / "src").glob("*.rt"):
            text = strip(path.read_text())
            if path.stem == "main":
                # A program's root needs the server, so its modules become a library instead.
                modules = "".join(f"{test}pub mod {name};\n" for test, name in MODULE.findall(text))
                (sources / "lib.rs").write_text(modules)
            else:
                (sources / f"{path.stem}.rs").write_text(text)


main()
