require 'zeitwerk'

loader = Zeitwerk::Loader.for_gem
# This file is a standalone script loaded by the reserve_proxmox_container executable: it defines a top-level class, not a namespaced one.
loader.ignore("#{__dir__}/hybrid_platforms_conductor/hpc_plugins/provisioner/proxmox/proxmox_waiter.rb")
loader.setup

# Main module giving all needed classes to define composable agents.
module HybridPlatformsConductor
end

# Apply our patches on other gems' and Ruby's core classes
HybridPlatformsConductor::CoreExtensions.apply!
HybridPlatformsConductor::CurrentDirMonitor.apply!
