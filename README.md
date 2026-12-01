# TuyaKit #

Swift package to interface with Tuya WiFi smart devices, allowing you to fully control Tuya/SmartLife-branded devices, like light bulbs, switches etc.

## Features ##

* All running over the local network - no interaction with Tuya servers
* Zigbee Tuya gateway support
* Fully asynchronous using Swift 6 Strict Concurrency
* Swift Testing test suite
* Event streams to get notified when device values change
* Very reliable in testing
    * Tested many different network failure modes, power outages
    * Has been tested with 10s of active connections running continuously for days without issue
* Wide platform support (macOS, iOS, visionOS, Linux)
* Robust and granular error reporting
* Type-safe and Swifty
* Supports v3.3, v3.4 and v3.5 devices
* Local device discovery over UDP

TuyaKit is inspired by the great work of tinytuya (by jasonacox and others), and various other Tuya-related projects.

More information and examples coming soon.
