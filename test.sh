#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
clang -std=c11 -Wall -Werror -O1 -fsanitize=address,undefined Tests/Pipe.c -o build/pipe-tests
./build/pipe-tests
clang -fobjc-arc -Wall -Werror Tests/Preview.m Panel.m -framework Cocoa -o build/preview
./build/preview
clang -fobjc-arc -Wall -Werror -O1 -fsanitize=address,undefined Tests/Routes.m -framework Cocoa -framework CoreAudio -o build/route-tests
./build/route-tests
