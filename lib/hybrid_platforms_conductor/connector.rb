require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor
  # Base class for any connector
  class Connector < Plugin
    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param cmd_runner [CmdRunner] Command executor to be used.
    # @param nodes_handler [NodesHandler] NodesHandler to be used.
    # @param actions_executor [ActionsExecutor] ActionsExecutor to be used.
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new,
      nodes_handler: NodesHandler.new,
      actions_executor: ActionsExecutor.new
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @cmd_runner = cmd_runner
      @nodes_handler = nodes_handler
      @actions_executor = actions_executor
      # If the connector has an initializer, use it
      init if respond_to?(:init)
    end

    # Prepare a connector to be run for a given node in a given context.
    # It is required to call this method before using the following methods:
    #
    # - remote_bash
    # - run_cmd
    #
    # @param node [String] The node this connector is currently targeting
    # @param timeout [Integer, nil] Timeout this connector's process should have (in seconds), or nil if none
    # @param stdout_io [IO] IO to log stdout to
    # @param stderr_io [IO] IO to log stderr to
    def prepare_for(node, timeout, stdout_io, stderr_io)
      @node = node
      @timeout = timeout
      @stdout_io = stdout_io
      @stderr_io = stderr_io
    end

    # rubocop:disable Lint/UnusedMethodArgument
    # Prepare connections to a given set of nodes.
    # Useful to prefetch metadata or open bulk connections.
    # This method is supposed to be overridden by sub-classes (hence the rubocop exception).
    #
    # @param nodes [Array<String>] Nodes to prepare the connection to
    # @param no_exception [Boolean] Should we still continue if some nodes have connection errors?
    # @yield [connected_nodes] Code called with the connections prepared.
    # @yieldparam connected_nodes [Array<String>] The list of connected nodes (should be equal to nodes unless
    #   no_exception == true and some nodes failed to connect)
    def with_connection_to(nodes, no_exception: false)
      yield nodes
    end
    # rubocop:enable Lint/UnusedMethodArgument

    private

    # Run a command.
    # Handle the redirection of standard output and standard error to file and stdout depending on the context of the run.
    #
    # @param cmd [String, SecretString] The command to be run
    # @param force_bash [Boolean] If true, then make sure command is invoked with bash instead of sh
    # @return [Array<Array(Integer, String, String)>] Exit code, standard output, then error output
    def run_cmd(cmd, force_bash: false)
      @cmd_runner.run_cmd(
        cmd,
        timeout: @timeout,
        log_to_stdout: false,
        log_stdout_to_io: @stdout_io,
        log_stderr_to_io: @stderr_io,
        force_bash: force_bash
      )
    end
  end
end
