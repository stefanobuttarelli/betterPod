#!/bin/sh
# Materialize the console Go source used for parity captures from Git history.
set -eu
mkdir -p "$1"
git archive 576cebac0daf014f3fb4d0ad0efc83dd1516d081 src go.mod go.sum third_party | tar -xf - -C "$1"
