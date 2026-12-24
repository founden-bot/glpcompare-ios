# start the robot again (it did not start on a slow Mac); up to 4 tries
nohup bash -c 'for t in 1 2 3 4; do
 xcodebuild test-without-building -project Try.xcodeproj -scheme Try -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath /tmp/dd -only-testing:Robot/Drive -parallel-testing-enabled NO -test-timeouts-enabled NO > /tmp/drive.log 2>&1
 echo "retry $t ended $? at $(date -u +%T)" >> /tmp/out/session.log
 [ -f /tmp/out/done-1 ] && break
done' > /dev/null 2>&1 &
