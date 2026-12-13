#!/bin/sh
# Fail fast, with a clear message, when the runner has no iOS 26.2 simulator runtime.
if xcrun simctl list runtimes available | grep -q "iOS 26.2"; then
  exit 0
fi
echo "::error::This runner has no iOS 26.2 simulator runtime. Installed runtimes:"
xcrun simctl list runtimes
exit 1
