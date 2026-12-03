require 'net/ssh'
require 'socket'
require 'timeout'
require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor

  # Base class for any provisioner
  class Provisioner < Plugin

    include LoggerHelpers

    # Constructor
    #
    # Parameters::
    # * *node* (String): Node for which we provision a running instance
    # * *environment* (String): Environment for which this running instance is provisioned [default: 'production']
    # * *logger* (Logger): Logger to be used [default: Logger.new(STDOUT)]
    # * *logger_stderr* (Logger): Logger to be used for stderr [default: Logger.new(STDERR)]
    # * *config* (Config): Config to be used. [default: Config.new]
    # * *cmd_runner* (CmdRunner): Command executor to be used. [default: CmdRunner.new]
    # * *nodes_handler* (NodesHandler): Nodes handler to be used. [default: NodesHandler.new]
    # * *actions_executor* (ActionsExecutor): Actions Executor to be used. [default: ActionsExecutor.new]
    def initialize(
      node,
      environment: 'production',
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new,
      nodes_handler: NodesHandler.new,
      actions_executor: ActionsExecutor.new
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @node = node
      @environment = environment
      @cmd_runner = cmd_runner
      @nodes_handler = nodes_handler
      @actions_executor = actions_executor
    end

    # Return the default timeout to apply when waiting for an instance to be started/stopped...
    #
    # Result::
    # * Integer: The timeout in seconds
    def default_timeout
      300
    end

    # Provision a running instance for the needed node and environment.
    # If the instance is already created, re-uses it.
    # If the instance is already running, re-uses it.
    # Enriches the nodes handler information with the instance metadata as well.
    # Calls client code only when the instance is up and running, and fail otherwise.
    #
    # Parameters::
    # * *stop_on_exit* (Boolean): Do we stop the instance when exiting? [default: false]
    # * *destroy_on_exit* (Boolean): Do we destroy the instance when exiting? Ignored if stop_on_exit is false [default: false]
    # * *port* (Integer or nil): Port to wait to be opened, or nil if none [default: nil]
    # * Proc: Client code called with the instance up and running
    def with_running_instance(stop_on_exit: false, destroy_on_exit: false, port: nil)
      log_debug "[ #{@node}/#{@environment} ] - Create instance..."
      create
      begin
        wait_for_state!(%i[running created exited])
        if %i[created exited].include?(state)
          log_debug "[ #{@node}/#{@environment} ] - Start instance..."
          start
        end
        begin
          wait_for_state!(:running)
          instance_ip = ip
          if instance_ip.nil?
            log_debug "[ #{@node}/#{@environment} ] - No host_ip linked to the instance."
          elsif instance_ip != @nodes_handler.get_host_ip_of(@node)
            log_debug "[ #{@node}/#{@environment} ] - Set host_ip to #{instance_ip}."
            # The instance is running on an IP that is not the one registered by default in the metadata.
            # Make sure we update it.
            @nodes_handler.override_metadata_of @node, :host_ip, instance_ip
            @nodes_handler.invalidate_metadata_of @node, :host_keys
            # Make sure the SSH transformations don't apply to this node
            @config.ssh_connection_transforms.replace(@config.ssh_connection_transforms.map do |ssh_transform_info|
              {
                nodes_selectors_stack: ssh_transform_info[:nodes_selectors_stack].map do |nodes_selector|
                  @nodes_handler.select_nodes(nodes_selector).reject { |selected_node| selected_node == @node }
                end,
                transform: ssh_transform_info[:transform]
              }
            end)
          end
          wait_for_port!(port) if port
          yield
        ensure
          if stop_on_exit
            log_debug "[ #{@node}/#{@environment} ] - Stop instance..."
            stop
            wait_for_state!(:exited)
          end
        end
      ensure
        if stop_on_exit && destroy_on_exit
          log_debug "[ #{@node}/#{@environment} ] - Destroy instance..."
          destroy
        end
      end
    end

    # Wait for an instance to be in a given state.
    #
    # Parameters::
    # * *states* (Symbol or Array<Symbol>): States (or single state) the instance should be in
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    # Result::
    # * Boolean: Is the instance in one of the expected states?
    def wait_for_state(states, timeout = default_timeout)
      states = [states] unless states.is_a?(Array)
      log_debug "[ #{@node}/#{@environment} ] - Wait for instance to be in state #{states.join(', ')} (timeout #{timeout})..."
      current_state = nil
      remaining_timeout = timeout
      until states.include?(current_state)
        start_time = Time.now
        current_state = state
        sleep 1 unless states.include?(current_state)
        remaining_timeout -= Time.now - start_time
        break if remaining_timeout <= 0
      end
      log_debug "[ #{@node}/#{@environment} ] - Instance is in state #{current_state}"
      states.include?(current_state)
    end

    # Wait for an instance to be in a given state, and fail if it can't.
    #
    # Parameters::
    # * *states* (Symbol or Array<Symbol>): States (or single state) the instance should be in
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    def wait_for_state!(states, timeout = default_timeout)
      states = [states] unless states.is_a?(Array)
      raise "[ #{@node}/#{@environment} ] - Instance fails to be in a state among (#{states.join(', ')}) with timeout #{timeout}. Currently in state #{state}" unless wait_for_state(states, timeout)
    end

    # Return the IP address to use to reach an instance.
    # A provisioner might not provide an instance's IP (this information is optional), in which case the node's
    # known IP is used. Never return nil silently for network operations: connecting to a nil host would target
    # localhost, hence testing the host's own services instead of the instance's.
    #
    # Result::
    # * String or nil: The IP to use to reach the instance, or nil if none is known
    def instance_host_ip
      guest_ip = ip
      guest_ip = nil if guest_ip.to_s.empty?
      guest_ip || @nodes_handler.get_host_ip_of(@node)
    end

    # Wait for a given ip/port to be listening before continuing.
    #
    # Parameters::
    # * *port* (Integer): Port to wait for
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    # Result::
    # * Boolean: Is port listening?
    def wait_for_port(port, timeout = default_timeout)
      instance_ip = instance_host_ip
      raise "[ #{@node}/#{@environment} ] - Can't wait for port #{port} to be opened: no IP is known for this instance." if instance_ip.nil?

      log_debug "[ #{@node}/#{@environment} ] - Wait for #{instance_ip}:#{port} to be opened (timeout #{timeout})..."
      port_listening = false
      remaining_timeout = timeout
      until port_listening
        start_time = Time.now
        port_listening =
          begin
            Socket.tcp(instance_ip, port, connect_timeout: remaining_timeout) { true }
          rescue Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::EADDRNOTAVAIL, Errno::ETIMEDOUT
            log_warn "[ #{@node}/#{@environment} ] - Can't connect to #{instance_ip}:#{port}: #{$ERROR_INFO}"
            false
          end
        sleep 1 unless port_listening
        remaining_timeout -= Time.now - start_time
        break if remaining_timeout <= 0
      end
      log_debug "[ #{@node}/#{@environment} ] - #{instance_ip}:#{port} is#{port_listening ? '' : ' not'} opened."
      port_listening
    end

    # Wait for a given ip/port to be listening before continuing.
    # Fail if it does not listen.
    #
    # Parameters::
    # * *port* (Integer): Port to wait for
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    def wait_for_port!(port, timeout = default_timeout)
      raise "[ #{@node}/#{@environment} ] - Instance fails to have port #{port} opened with timeout #{timeout}." unless wait_for_port(port, timeout)
    end

    # Return the SSH banner sent by an instance, if any.
    # Accepting a TCP connection does not mean that the SSH server is able to serve SSH: it might close the connection
    # before sending its banner (while it initializes, for example). Getting this banner is the most reliable way to
    # know that the SSH server is ready to be used, and it is also a useful debugging information.
    #
    # Parameters::
    # * *port* (Integer): SSH port to connect to
    # * *timeout* (Integer): Timeout to get the banner, in seconds [default: 5]
    # Result::
    # * String or nil: The banner sent by the SSH server, or nil if none has been received
    def ssh_banner(port, timeout = 5)
      instance_ip = instance_host_ip
      raise "[ #{@node}/#{@environment} ] - Can't get the SSH banner on port #{port}: no IP is known for this instance." if instance_ip.nil?

      start_time = Time.now
      banner = nil
      begin
        Socket.tcp(instance_ip, port, connect_timeout: timeout) do |socket|
          Timeout.timeout([timeout - (Time.now - start_time), 0.1].max) { banner = socket.gets }
        end
      rescue SystemCallError, IOError, Timeout::Error, SocketError
        banner = nil
      end
      log_debug "[ #{@node}/#{@environment} ] - SSH banner from #{instance_ip}:#{port}: #{banner.inspect} (got in #{(Time.now - start_time).round(1)}s)"
      banner
    end

    # Wait for an instance to accept SSH connections.
    # An SSH server can be listening while still being unable to serve SSH: for example while the OS is booting
    # and PAM rejects the connection with "System is booting up. See pam_nologin(8)", or when the SSH server
    # resets connections because it is still initializing.
    # As net-ssh's password authentication does not retry a rejected password (it asks for one instead, which
    # fails with Errno::ENOTTY when there is no TTY), retry the whole connection until it succeeds.
    #
    # Parameters::
    # * *port* (Integer): SSH port to connect to
    # * *user* (String): User to connect with
    # * *password* (String or nil): Password to use, or nil for none [default: nil]
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    # Result::
    # * Boolean: Is the instance accepting SSH connections?
    def wait_for_ssh(port, user, password = nil, timeout = default_timeout)
      instance_ip = instance_host_ip
      raise "[ #{@node}/#{@environment} ] - Can't wait for SSH on port #{port}: no IP is known for this instance." if instance_ip.nil?

      log_debug "[ #{@node}/#{@environment} ] - Wait for SSH #{user}@#{instance_ip}:#{port} to be ready (timeout #{timeout})..."
      ssh_ok = false
      # A rejected password does not heal by itself: retry it only a few times, as every failing attempt consumes
      # a pre-authentication slot on the SSH server.
      remaining_auth_retries = 2
      start_time = Time.now
      # Exponential backoff: hammering a server that is still initializing only makes it worse.
      sleep_time = 1
      loop do
        remaining_time = timeout - (Time.now - start_time)
        # First wait for the SSH server to answer as an SSH server: some are listening while still initializing,
        # and then close connections before even sending their banner.
        banner = ssh_banner(port, [remaining_time, 5].min)
        if banner.nil? || !banner.start_with?('SSH-')
          log_debug "[ #{@node}/#{@environment} ] - SSH #{user}@#{instance_ip}:#{port} is not serving SSH yet."
        else
          begin
            ssh_options = {
              port: port,
              verify_host_key: :never,
              # Never let net-ssh prompt on a terminal: this fails with Errno::ENOTTY when there is no TTY
              non_interactive: true,
              # Don't let a hanging attempt eat the whole retry budget
              timeout: [remaining_time, 10].min
            }
            # Don't pass nil values: net-ssh rejects them (they have to be omitted to get the default behaviour)
            ssh_options.merge!(password: password, auth_methods: ['password']) unless password.nil?
            Net::SSH.start(instance_ip, user, **ssh_options) { ssh_ok = true }
          rescue Net::SSH::AuthenticationFailed => e
            remaining_auth_retries -= 1
            log_warn "[ #{@node}/#{@environment} ] - SSH authentication failed on #{instance_ip}:#{port}: #{e.class} (#{e.message})"
          rescue Net::SSH::Exception, SystemCallError, IOError, SocketError => e
            # Those errors are expected while the SSH server is still initializing
            log_warn "[ #{@node}/#{@environment} ] - SSH is not ready yet on #{instance_ip}:#{port}: #{e.class} (#{e.message})"
          end
        end
        break if ssh_ok || remaining_auth_retries.negative? || Time.now - start_time >= timeout

        sleep_duration = [sleep_time, timeout - (Time.now - start_time)].min
        sleep sleep_duration if sleep_duration.positive?
        sleep_time = [sleep_time * 2, 8].min
      end
      log_debug "[ #{@node}/#{@environment} ] - SSH #{user}@#{instance_ip}:#{port} #{ssh_ok ? 'is ready' : 'is not ready'}."
      ssh_ok
    end

    # Wait for an instance to accept SSH connections, and fail if it does not.
    #
    # Parameters::
    # * *port* (Integer): SSH port to connect to
    # * *user* (String): User to connect with
    # * *password* (String or nil): Password to use, or nil for none [default: nil]
    # * *timeout* (Integer): Timeout before failing, in seconds [default = default_timeout]
    def wait_for_ssh!(port, user, password = nil, timeout = default_timeout)
      raise "[ #{@node}/#{@environment} ] - Instance fails to accept SSH connections on port #{port} with timeout #{timeout}." unless wait_for_ssh(port, user, password, timeout)
    end

    # Return the IP address of an instance.
    # Prerequisite: create has been called before.
    # [API] - This method is optional
    #
    # Result::
    # * String or nil: The instance IP address, or nil if this information is not relevant
    def ip
      nil
    end

    # Return the logs of an instance, if available.
    # Useful to debug what happens inside an instance (like a failing SSH server).
    # [API] - This method is optional
    #
    # Result::
    # * String or nil: The instance's logs, or nil if this information is not available
    def logs
      nil
    end

  end

end
