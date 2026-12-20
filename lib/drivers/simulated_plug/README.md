# simulated_plug

A **simulated**, power-only proof driver for the Apollo driver platform.
It is not a real vendor protocol and never touches hardware or the
network: `send_command` appends the built command (`power on` /
`power off`) to the file named by `$SIMPLUG_LOG` when that variable is
set, and discards it otherwise.

It exists to prove, end to end and with no hardware:

- a driver declaring only the `power` capability (endpoint kind `none`,
  no address/port) is discovered, verified, and registered like any
  other plugin;
- the checker rejects light verbs (`brightness`, `hsv`, `temp`) on a
  power-only device before any device is contacted;
- the registered-device flow (`apollo devices add`, then a scene naming
  only the logical device) works for non-light devices.

Build: part of the normal CMake build (`libapollo_simulated_plug.so`).
