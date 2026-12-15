require 'monitor'

# The git gem executes all git commands through its Git::CommandLine implementations.
require 'git'

# Decorate methods changing the process' current directory with a mutex to ensure they have an exclusive access
module HybridPlatformsConductor
  # Implement a global monitor to protect accesses to the current directory.
  # This is needed as the OS concept of current directory is not thread-safe: it is linked to a process, and we need to have
  # thread-safe code running (mainly for parallel deployment and tests).
  module CurrentDirMonitor
    class << self
      attr_reader :monitor
    end

    @monitor = Monitor.new

    # Decorate a given method with the monitor.
    #
    # @param module_to_decorate [Module] The module including the method to decorate
    # @param method_name [Symbol] The method name to be decorated
    def self.decorate_method(module_to_decorate, method_name)
      original_method_name = :"__hpc__#{method_name}__undecorated__"
      module_to_decorate.alias_method original_method_name, method_name
      module_to_decorate.define_method(method_name) do |*args, **kwargs, &block|
        result = nil
        CurrentDirMonitor.monitor.synchronize do
          # puts "TID #{Thread.current.object_id} from #{caller[2]} - Current dir monitor taken from #{Dir.pwd}"
          result = send(original_method_name, *args, **kwargs, &block)
          # puts "TID #{Thread.current.object_id} from #{caller[2]} - Current dir monitor released back to #{Dir.pwd}"
        end
        result
      end
    end

    # Decorate all the methods that need to be protected by this monitor.
    # This is idempotent.
    #
    # @return [void]
    def self.apply!
      return if @applied

      @applied = true
      decorate_method(Dir.singleton_class, :chdir)
      decorate_method(File.singleton_class, :expand_path)
      decorate_method(IO.singleton_class, :popen)
      # Since git gem 5.0, Git::Lib has been removed: git commands are now executed by the
      # Git::CommandLine implementations, which are the new funnel to protect.
      decorate_method(Git::CommandLine::Capturing, :run)
      decorate_method(Git::CommandLine::Streaming, :run)
    end
  end
end
