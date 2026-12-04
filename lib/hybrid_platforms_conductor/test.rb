require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor

  # Common ancestor to any test class
  class Test < Plugin

    class << self

      # A NodesHandler instance that can be useful for test classes that need to access nodes information
      attr_accessor :nodes_handler

    end

    # Get errors encountered
    #   Array<String>
    attr_reader :errors

    # Get the test name
    #   String
    attr_reader :name

    # Get the platform being tested, or nil for global tests
    #   PlatformHandler, nil
    attr_reader :platform

    # Get the node name being tested, or nil for global and platform tests
    #   String, nil
    attr_reader :node

    # Expected failure, or nil if not expected to fail
    #   String, nil
    attr_reader :expected_failure

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param cmd_runner [CmdRunner] Command executor to be used.
    # @param nodes_handler [NodesHandler] Nodes handler to be used.
    # @param actions_executor [ActionsExecutor] Actions Executor to be used.
    # @param deployer [Deployer] Deployer that can be used by tests
    # @param name [String] Name of the test being instantiated
    # @param platform [PlatformHandler] Platform handler for which the test is instantiated, or nil if global or node specific
    # @param node [String] Node name for which the test is instantiated, or nil if global or platform specific
    # @param expected_failure [String, nil] Expected failure, or nil if not expected to fail
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new,
      nodes_handler: NodesHandler.new,
      actions_executor: ActionsExecutor.new,
      deployer: Deployer.new,
      name: 'unknown_test',
      platform: nil,
      node: nil,
      expected_failure: nil
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @cmd_runner = cmd_runner
      @nodes_handler = nodes_handler
      @actions_executor = actions_executor
      @deployer = deployer
      @name = name
      @platform = platform
      @node = node
      @expected_failure = expected_failure
      @errors = []
      @executed = false
    end

    # Get a String identifier of this test, useful for outputing messages
    #
    # @return [String] Identifier of this test
    def to_s
      test_desc =
        if !node.nil?
          "Node #{@node}"
        elsif !platform.nil?
          "Platform #{@platform.name}"
        else
          'Global'
        end
      "#< Test #{name} - #{test_desc} >"
    end

    # Assert an equality
    #
    # @param tested_object [Object] The object being tested
    # @param expected_object [Object] The object being expected
    # @param error_msg [String] Error message to associate in case of inequality
    # @param details [String, nil] Additional details, or nil if none
    def assert_equal(tested_object, expected_object, error_msg, details = nil)
      error error_msg, details unless tested_object == expected_object
    end

    # Assert a String match
    #
    # @param tested_object [String] The object being tested
    # @param expected_object [Regex] The object being expected
    # @param error_msg [String] Error message to associate in case of inequality
    # @param details [String, nil] Additional details, or nil if none
    def assert_match(tested_object, expected_object, error_msg, details = nil)
      error error_msg, details unless tested_object =~ expected_object
    end

    # Register an error
    #
    # @param message [String] The error message
    # @param details [String, nil] Additional details, or nil if none
    def error(message, details = nil)
      log_error "[ #{self} ] - #{message}#{"\n#{details}" unless details.nil?}" if @expected_failure.nil?
      @errors << message
    end

    # Mark the test has being executed
    def executed
      @executed = true
    end

    # Has the test been executed?
    #
    # @return [Boolean] Has the test been executed?
    def executed?
      @executed
    end

    # Limit the list of platform types for these tests.
    #
    # @return [Array<Symbol>, nil] List of platform types allowed for this test, or nil for all
    def self.only_on_platforms
      nil
    end

    # Limit the list of nodes for these tests.
    #
    # @return [Array<String, Regex>, nil] List of nodes allowed for this test, or nil for all. Regular expressions matching node names can also be used.
    def self.only_on_nodes
      nil
    end

  end

end
