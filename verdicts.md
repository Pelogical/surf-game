# MobileBuildMCP 2.7.1 on 15.8.2 / Xcode 26.3
| capability | evidence | verdict |
|---|---|---|
| build-and-run (install) | simctl listapps shows com.pelogical.surfexe | PASS |
| launch-app | app process running (launchctl) | PASS |
| screenshot | tool file screenshot_optimized_1417505f-6563-44dc-baf9-5087274e2c45.jpg; PSNR vs simctl: average:14.36 | CHECK |
| snapshot-ui (menu) | 0 element refs; labels:  | CHECK |
| tap | no element refs to tap (tap takes --element-ref only, no x/y) | FAIL |
| ride idle control | PSNR 1 s apart with no input: average:22.89 | INFO |
| swipe (ride) | ref=none; PSNR: average:15.02; exit/log in log.md | CHECK |
| gesture preset | PSNR vs after-swipe: average:20.36 | CHECK |
| app alive after input | process running | PASS |
| record-video |  4492444 bytes, (null) s | PASS |
