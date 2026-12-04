require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor

  # Base class for any action that could be run on a node.
  class Action < Plugin

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param cmd_runner [CmdRunner] Command executor to be used.
    # @param actions_executor [ActionsExecutor] Actions Executor to be used.
    # @param action_info [Object, nil] Action info needed to setup the action, or nil if none
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new,
      actions_executor: ActionsExecutor.new,
      action_info: nil
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @cmd_runner = cmd_runner
      @actions_executor = actions_executor
      @action_info = action_info
      setup(@action_info) if respond_to?(:setup)
    end

    # Do we need a connector to execute this action on a node?
    #
    # @return [Boolean] Do we need a connector to execute this action on a node?
    def need_connector?
      false
    end

    # Prepare an action to be run for a given node in a given context.
    # It is required to call this method before executing the action.
    #
    # @param node [String] The node this actions is targetting
    # @param connector [Connector, nil] Connector to use to connect to this node, or nil if none
    # @param timeout [Integer, nil] Timeout this action should have (in seconds), or nil if none
    # @param stdout_io [IO] IO to log stdout to
    # @param stderr_io [IO] IO to log stderr to
    def prepare_for(node, connector, timeout, stdout_io, stderr_io)
      @node = node
      @connector = connector
      @timeout = timeout
      @stdout_io = stdout_io
      @stderr_io = stderr_io
      @connector&.prepare_for(@node, @timeout, @stdout_io, @stderr_io)
    end

    private

    # Run a command.
    # Handle the redirection of standard output and standard error to file and stdout depending on the context of the run.
    #
    # @param cmd [String] The command to be run
    # @return [Array<Array(Integer, String, String)>] Exit code, standard output, then error output
    def run_cmd(cmd)
      @cmd_runner.run_cmd(
        cmd,
        timeout: @timeout,
        log_to_stdout: false,
        log_stdout_to_io: @stdout_io,
        log_stderr_to_io: @stderr_io
      )
    end

  end

end
