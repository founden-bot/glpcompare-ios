#!/bin/bash
# Their own walk over every screen, then ours from first open to a seller's page.
adb install -r app.apk
python3 -u app-src/scripts/walk.py shots > out/their-walk.log 2>&1; tail -3 out/their-walk.log
cp shots/doses.png out/their-doses.png 2>/dev/null
adb uninstall co.glp1prices.app
python3 -u android-walk/walk.py out > out/walk.log 2>&1; cat out/walk.log
grep -q "walked every screen" out/their-walk.log && grep -q "^WALK DONE" out/walk.log
