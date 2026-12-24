#!/bin/zsh
# Usage: Tests/build.sh <output folder> [test…]   Compiles the app once as a library, then every test against it, a few at a time.
cd "${0:h}/.." || exit 1
O=$1; shift; mkdir -p $O
opt=(-Onone); [ -n "$FAST" ] && opt=(-O)
swiftc $opt -D DEBUG -swift-version 5 -enable-testing -parse-as-library -emit-library -static -emit-module -module-name CurvikoKit -o $O/libCurvikoKit.a -emit-module-path $O/CurvikoKit.swiftmodule Sources/Curviko/*.swift > $O/kit.log 2>&1 || { grep "error:" $O/kit.log | sort -u | head -20; exit 1; }
T=($@); [ $#T = 0 ] && T=($(ls -d Tests/*/ | xargs -n1 basename))
one() { t=$1; mkdir -p $O/$t; { echo "@testable import CurvikoKit"; cat Tests/$t/main.swift; } > $O/$t/main.swift
  swiftc -Onone -swift-version 5 -I $O -L $O -lCurvikoKit -o $O/$t/t $O/$t/main.swift > $O/$t/build.log 2>&1 && echo "$t ok" || { echo "$t FAILED"; grep "error:" $O/$t/build.log | head -5; }; }
n=0; for t in $T; do one $t & (( ++n % 4 == 0 )) && wait; done; wait
