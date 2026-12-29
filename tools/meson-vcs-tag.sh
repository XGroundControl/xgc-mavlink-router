#!/bin/bash

set -e

dir=$1
GIT_VERSION=

cd "$dir"
# Modified by XGC contributors to use the product version in product builds.
if [ -f .xgc2/product.yml ]; then
    version=$(awk -F': *' '/^version:/ {print $2; exit}' .xgc2/product.yml)
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$ ]] || exit 1
    printf '%s\n' "$version"
    exit 0
fi
if [ -e .git ]; then
    # if repo is cloned with something like --depth=1 we may not have any tag
    GIT_VERSION=$(git describe --tags --dirty=+ --match 'v*' 2>/dev/null) || true
    if [ -z "$GIT_VERSION" ]; then
        GIT_VERSION="$(git rev-parse --short HEAD)" || true
    fi

    if [ -z "$GIT_VERSION" ]; then
        GIT_VERSION="VERSION"
    fi
fi

if [ -z "$GIT_VERSION" ]; then
    GIT_VERSION="VERSION"
fi

echo $GIT_VERSION
