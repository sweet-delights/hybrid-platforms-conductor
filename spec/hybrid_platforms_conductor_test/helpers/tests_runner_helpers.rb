module HybridPlatformsConductorTest
  module Helpers
    module TestsRunnerHelpers
      # Register test plugins in a tests runner instance
      #
      # @param tests_runner [TestsRunner] The Tests Runner instance that need the plugins
      # @param tests_plugins [Hash{Symbol => Class}] List of tests plugins, per test name
      def register_test_plugins(tests_runner, tests_plugins)
        tests_runner.instance_variable_set(:@tests_plugins, tests_plugins)
      end

      # Register tests report plugins in a tests runner instance
      #
      # @param tests_runner [TestsRunner] The Tests Runner instance that need the plugin
      # @param tests_report_plugins [Hash{Symbol => Class}] List of tests plugins, per test name
      def register_tests_report_plugins(tests_runner, tests_report_plugins)
        tests_runner.instance_variable_set(:@reports_plugins, tests_report_plugins)
      end

      # Get a test Tests Runner
      #
      # @return [Deployer] Tests Runner on which we can do testing
      def test_tests_runner
        @tests_runner ||= HybridPlatformsConductor::TestsRunner.new(
          logger: logger,
          logger_stderr: logger,
          config: test_config,
          cmd_runner: test_cmd_runner,
          platforms_handler: test_platforms_handler,
          nodes_handler: test_nodes_handler,
          actions_executor: test_actions_executor,
          deployer: test_deployer
        )
        @tests_runner
      end
    end
  end
end
