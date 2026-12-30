#!/bin/bash
# Cloud sessions list the package registries in NO_PROXY, but only the policy proxy can reach them.
# This sends one command's registry traffic through that proxy.
export NO_PROXY="localhost,127.0.0.1,::1" no_proxy="localhost,127.0.0.1,::1" npm_config_noproxy="localhost,127.0.0.1"
exec "$@"
