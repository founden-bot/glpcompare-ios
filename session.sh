#!/bin/bash
export PATH="/tmp/x/xcodegen/bin:$PATH"
mkdir -p /tmp/out /tmp/cmd
REPO=$PWD
python3 web/server.py > /tmp/server.err 2>&1 &
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
c=[(rt,x) for rt,xs in d.items() if "iOS" in rt for x in xs if x["name"].startswith("iPhone") and "Pro Max" in x["name"]]
c.sort(key=lambda p:(p[0],p[1]["name"])); print(c[-1][1]["udid"])')
export UDID
push() { # part
  cp /tmp/drive.log /tmp/out/xcodebuild.log 2>/dev/null; [ -f /tmp/out/xcodebuild.log ] && { tail -c 20000 /tmp/out/xcodebuild.log > /tmp/t; cp /tmp/t /tmp/out/xcodebuild.log; }
  (rm -rf /tmp/res; cp -R /tmp/out /tmp/res; cd /tmp/res; git init -q; git config user.name build; git config user.email build@users.noreply.github.com
  git add -A; git commit -qm "results $(date -u +%T)"; git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" HEAD:refs/heads/safari-try-results)
}
build() {
  xcodegen generate --quiet && xcodebuild build-for-testing -project Try.xcodeproj -scheme Try -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath /tmp/dd > /tmp/build.log 2>&1
  c=$?; grep -E "error:" /tmp/build.log | sort -u | head -30 > /tmp/out/build-errors.txt; echo "build $c at $(date -u +%T)" >> /tmp/out/session.log; return $c
}
drive() {
  xcodebuild test-without-building -project Try.xcodeproj -scheme Try -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath /tmp/dd -only-testing:Robot/Drive -parallel-testing-enabled NO -test-timeouts-enabled NO > /tmp/drive.log 2>&1
  echo "drive ended $? at $(date -u +%T)" >> /tmp/out/session.log
}
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100
{ xcodebuild -version; xcrun simctl list runtimes | grep iOS; xcrun simctl list devices | grep "$UDID"; } >> /tmp/out/session.log
build; push
xcrun simctl openurl "$UDID" http://localhost:8123/page.html > /dev/null 2>&1
drive & DRIVE=$!
last=""; n=0; cmdsum=""; runsum=""; srcsum=$(cat Host/* Robot/* project.yml | shasum); idle=0; sum=""
while [ $SECONDS -lt 4600 ] && [ $idle -lt 180 ]; do
  git fetch -q --depth 1 origin safari-try && head=$(git rev-parse FETCH_HEAD)
  if [ "$head" != "$last" ]; then
    last=$head; idle=0; git reset -q --hard "$head"
    s=$(cat Host/* Robot/* project.yml | shasum)
    if [ "$s" != "$srcsum" ]; then srcsum=$s; pkill -f test-without-building; sleep 3; n=0; rm -f /tmp/cmd/* /tmp/out/done-*; build; drive & DRIVE=$!; fi
    s=$(shasum < run.sh); if [ "$s" != "$runsum" ]; then runsum=$s; bash run.sh > /tmp/out/run.txt 2>&1; fi
    s=$(shasum < cmd.txt); if [ "$s" != "$cmdsum" ]; then cmdsum=$s; n=$((n+1)); cp cmd.txt /tmp/cmd/.t; mv /tmp/cmd/.t /tmp/cmd/$n.txt; fi
  fi
  s=$(ls -l /tmp/out | shasum); if [ "$s" != "$sum" ]; then push; sum=$(ls -l /tmp/out | shasum); idle=0; fi
  sleep 5; idle=$((idle+1))
done
push
