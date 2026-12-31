#!/bin/zsh
# Usage: Tests/run.sh <folder of Tests/build.sh>   Stops Curviko politely, runs everything, and opens Curviko again.
# Tests that change the real cursor run one after another; the others at the same time. Measurements run last, alone.
cd "${0:h}/.." || exit 1
O=$1; swiftc -o $O/w Tests/w.swift 2>/dev/null; swiftc -o $O/rd Tests/rd.swift 2>/dev/null
$O/w | tr -d '\n ' | tr '}' '\n' | grep -E 'Height=(5[0-9][0-9]|6[0-5][0-9]);' | grep -qv 'Height=500;Width=500;' && { echo "EDITOR OPEN, nothing stopped"; exit 2; }
pkill -TERM -x Curviko; for i in {1..50}; do pgrep -x Curviko >/dev/null || break; sleep 0.1; done; pgrep -x Curviko && exit 1
go() { mkdir -p $O/$1; rm -rf -- "${O:?}/$1/data"; mkdir $O/$1/data; CURVIKO_DATA=$O/$1/data $O/$1/t $O/$1 > $O/$1/run.log 2>&1; echo "$1 $?: $(grep -cE '^ok' $O/$1/run.log) goed $(grep -E 'FAIL|Fatal|MISLUKT' $O/$1/run.log | head -8)"; }
(go t15) &
for t in review stress safety t21 t20 t19 t18 t17 t16 t14 t13 t12 t11 t10 t9 t8 t7 t6 t5 t4 t3 t2 fs; do go $t; done; wait
$O/rd; open build.noindex/Curviko.app
