# MAVLink Router

Routes MAVLink messages over serial, UDP and TCP endpoints.
This distribution includes per-endpoint outgoing message-rate limits.
See the [routing guide](docs/routing.md) and [upstream notices](NOTICE).

## Installation

On an Ubuntu system configured for the XGroundControl APT repository, run

~~~sh
sudo apt update
sudo apt install xgc-mavlink-router
mavlink-routerd --version
~~~

The executable runs directly. The optional unit requires systemd. Review your own
configuration before enabling the service. Existing operator configuration
belongs in /etc/mavlink-router.

## Build

Check out the pinned MAVLink headers and select an Ubuntu version.
The container build runs the native tests before packaging.

~~~sh
git submodule update --init -- modules/mavlink_c_library_v2
./.xgc2/scripts/build_deb_in_docker.sh --ubuntu-version 24.04
~~~

Ubuntu 20.04, 22.04 and 24.04 are supported on amd64 and arm64.
The [Apache license](LICENSE) and [MAVLink generated-code terms](LICENSES/MAVLink-COPYING)
are included in the Debian copyright file.
