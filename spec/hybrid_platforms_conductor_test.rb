require 'fileutils'
require 'tmpdir'
require 'webmock/rspec'
require 'hybrid_platforms_conductor'
require 'active_support/core_ext/module'

module HybridPlatformsConductorTest
  # Helpers for the tests
  module Helpers
    include ActionsExecutorHelpers
    include CmdbHelpers
    include CmdRunnerHelpers
    include ConfigHelpers
    include ConnectorSshHelpers
    include DeployerHelpers
    include ExecutablesHelpers
    include LineEndingsHelpers
    include NodesHandlerHelpers
    include PlatformHandlerHelpers
    include PlatformsHandlerHelpers
    include PluginsHelpers
    include ProvisionerProxmoxHelpers
    include ReportsHandlerHelpers
    include ServerlessChefHelpers
    include ServicesHandlerHelpers
    include TestsRunnerHelpers

    # Make sure the tested components are being reset before each test case
    RSpec.configure do |config|
      config.before do
        # We allow for connections by default.
        # Tests that need to test specifically connections at a given point call WebMock.disable_net_connect!
        WebMock.allow_net_connect!
        @actions_executor = nil
        @cmd_runner = nil
        @config = nil
        @deployer = nil
        @nodes_handler = nil
        @platforms_handler = nil
        @reports_handler = nil
        @services_handler = nil
        @tests_runner = nil
        ENV.delete 'hpc_platforms'
        ENV.delete 'hpc_ssh_gateways_conf'
        ENV.delete 'hpc_ssh_gateway_user'
        ENV.delete 'hpc_user_for_github'
        ENV.delete 'hpc_password_for_github'
        ENV.delete 'hpc_user_for_proxmox'
        ENV.delete 'hpc_password_for_proxmox'
        ENV.delete 'hpc_realm_for_proxmox'
        ENV.delete 'hpc_user_for_thycotic'
        ENV.delete 'hpc_password_for_thycotic'
        ENV.delete 'hpc_domain_for_thycotic'
        ENV.delete 'hpc_user_for_keepass'
        ENV.delete 'hpc_password_for_keepass'
        ENV.delete 'hpc_password_enc_for_keepass'
        ENV.delete 'hpc_key_file_for_keepass'
        ENV.delete 'hpc_certificates'
        ENV.delete 'hpc_interactive'
        ENV.delete 'hpc_test_cookbooks_path'
        # Set the necessary Hybrid Platforms Conductor environment variables
        ENV['hpc_ssh_user'] = 'test_user'
        HybridPlatformsConductor::ServicesHandler.packaged_deployments.clear
        HybridPlatformsConductorTest::TestAction.reset
        HybridPlatformsConductorTest::PlatformHandlerPlugins::Test.reset
        HybridPlatformsConductorTest::PlatformHandlerPlugins::Test2.reset
        HybridPlatformsConductorTest::TestsReportPlugin.reports = []
        HybridPlatformsConductorTest::ReportPlugin.generated_reports = []
        HybridPlatformsConductorTest::TestProvisioner.mocked_states = []
        HybridPlatformsConductorTest::TestProvisioner.mocked_ip = nil
        HybridPlatformsConductorTest::TestProvisioner.mocked_default_timeout = 1
        HybridPlatformsConductorTest::TestPlugins::Global.nbr_runs = 0
        HybridPlatformsConductorTest::TestPlugins::Global.fail = false
        HybridPlatformsConductorTest::TestPlugins::Platform.runs = []
        HybridPlatformsConductorTest::TestPlugins::Platform.fail_for = []
        HybridPlatformsConductorTest::TestPlugins::Platform.only_on_platform_types = nil
        HybridPlatformsConductorTest::TestPlugins::Platform.sleeps = {}
        HybridPlatformsConductorTest::TestPlugins::Node.runs = []
        HybridPlatformsConductorTest::TestPlugins::Node.fail_for = {}
        HybridPlatformsConductorTest::TestPlugins::Node.only_on_platform_types = nil
        HybridPlatformsConductorTest::TestPlugins::Node.only_on_nodes = nil
        HybridPlatformsConductorTest::TestPlugins::Node.sleeps = {}
        HybridPlatformsConductorTest::TestPlugins::NodeSsh.node_tests = {}
        HybridPlatformsConductorTest::TestPlugins::NodeSsh.only_on_platform_types = nil
        HybridPlatformsConductorTest::TestPlugins::NodeSsh.only_on_nodes = nil
        HybridPlatformsConductorTest::TestPlugins::NodeCheck.runs = []
        HybridPlatformsConductorTest::TestPlugins::NodeCheck.fail_for = []
        HybridPlatformsConductorTest::TestPlugins::NodeCheck.only_on_platform_types = nil
        HybridPlatformsConductorTest::TestPlugins::NodeCheck.only_on_nodes = nil
        HybridPlatformsConductorTest::TestPlugins::SeveralChecks.runs = []
        HybridPlatformsConductorTest::TestLogPlugin.calls = []
        HybridPlatformsConductorTest::TestLogPlugin.mocked_logs = {}
        HybridPlatformsConductorTest::TestLogNoReadPlugin.calls = []
        HybridPlatformsConductorTest::TestSecretsReaderPlugin.calls = []
        HybridPlatformsConductorTest::TestSecretsReaderPlugin.deployer = nil
        HybridPlatformsConductorTest::TestSecretsReaderPlugin.mocked_secrets = {}
        FileUtils.rm_rf './run_logs'
        FileUtils.rm_rf './testadmin.key.pub'
        FileUtils.rm_rf '/tmp/hpc_ssh'
        FileUtils.rm_rf './test_stdout'
        register_plugins(
          :log,
          {
            test_log: HybridPlatformsConductorTest::TestLogPlugin,
            test_log_no_read: HybridPlatformsConductorTest::TestLogNoReadPlugin
          },
          replace: false
        )
        # Make sure CMDB plugin classes loaded by test framework are not added automatically
        register_plugins(
          :cmdb,
          {
            config: HybridPlatformsConductor::HpcPlugins::Cmdb::Config,
            host_ip: HybridPlatformsConductor::HpcPlugins::Cmdb::HostIp,
            host_keys: HybridPlatformsConductor::HpcPlugins::Cmdb::HostKeys,
            platform_handlers: HybridPlatformsConductor::HpcPlugins::Cmdb::PlatformHandlers
          }
        )
      end

      # Tests needing a real Docker engine are integration tests: they must fail (and not be skipped) when no engine is
      # reachable, so that a broken Docker setup or a missing dependency can't make the tests pass for the wrong reason.
      config.before(:each, :requires_docker) do
        next if HybridPlatformsConductorTest::DockerEngine.available?

        raise "Docker engine is not reachable (#{HybridPlatformsConductorTest::DockerEngine.unavailable_reason}). " \
              'Those are integration tests needing a real Docker daemon: make sure Docker is installed and running ' \
              '(on WSL, enable Docker Desktop\'s WSL Integration for this distro, or set DOCKER_HOST). ' \
              'Use --tag ~requires_docker only if you deliberately want to run the tests without them.'
      end

      config.around do |example|
        # Make sure we activate warnings for the example to be run
        org_warnings = false
        RSpec.configure do |rspec_config|
          org_warnings = rspec_config.warnings?
          rspec_config.warnings = true
        end
        begin
          expect { example.run }.not_to output.to_stderr
        ensure
          RSpec.configure do |rspec_config|
            rspec_config.warnings = org_warnings
          end
        end
      end
    end

    private

    # Get the logger for tests
    #
    # @return [Logger] The logger to be used
    def logger
      if ENV['TEST_DEBUG'] == '1'
        logger = Logger.new($stdout)
        logger.level = Logger::DEBUG
        logger
      else
        # Still put the level, as when testing executables we use a file to test logs
        Logger.new('./test_stdout', level: :info)
      end
    end
  end
end
