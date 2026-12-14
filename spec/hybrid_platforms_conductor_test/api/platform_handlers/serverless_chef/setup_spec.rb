describe HybridPlatformsConductor::HpcPlugins::PlatformHandler::ServerlessChef do
  context 'when checking setup' do
    # The required Chef Workstation version of the test repositories
    let(:required_version) { '21.5' }

    # Make sure the tests do not depend on a license ID set in the environment
    around do |example|
      previous_license_id = ENV.delete('CHEF_LICENSE_ID')
      example.run
    ensure
      if previous_license_id.nil?
        ENV.delete('CHEF_LICENSE_ID')
      else
        ENV['CHEF_LICENSE_ID'] = previous_license_id
      end
    end

    # Get the command installing the required Chef Workstation version
    #
    # @param sudo [Boolean] Do we expect the installation to be run as root through sudo?
    # @param install_sh_url [String] Expected URL of the Chef install script
    # @return [String] The expected installation command
    def chef_workstation_install_cmd(sudo: true, install_sh_url: 'https://chefdownload-community.chef.io/install.sh?license_id=test-license-id')
      "set -o pipefail; curl -fsSL --fail \"#{install_sh_url}\" | #{'sudo ' if sudo}bash -s -- -P chef-workstation -v 21.5"
    end

    context 'with a platform having 1 node' do
      it 'does not install Chef Workstation when the required version is already installed' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [0, "Chef Workstation version: #{required_version}.211\n", ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'installs Chef Workstation when it is not installed' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [chef_workstation_install_cmd, proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'installs Chef Workstation when the PATH lookup cannot be run' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [:command_error, '', 'bash: bash: command not found'] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [chef_workstation_install_cmd, proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'does not install Chef Workstation when the required version is already installed in the default installation directory' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [0, "Chef Workstation version: #{required_version}.211\n", ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'does not install Chef Workstation when the installed version does not match the required one' do
        with_serverless_chef_platforms('1_node') do |platform|
          # No installation command is expected here: any attempt to install Chef Workstation would
          # call whoami (through @cmd_runner.root?) and then the installer, which are not mocked.
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [0, "Chef Workstation version: 20.2.100\n", ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'does not install Chef Workstation when the installed version is newer than the required one' do
        with_serverless_chef_platforms('1_node') do |platform|
          # No installation command is expected here: an already newer Chef Workstation must not be altered.
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [0, "Chef Workstation version: 22.1.100\n", ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'installs Chef Workstation when the installed version cannot be read' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [0, "Unexpected output\n", ''] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [chef_workstation_install_cmd, proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'installs Chef Workstation without sudo when run as root' do
        with_serverless_chef_platforms('1_node') do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [:command_error, '', 'bash: chef: command not found'] }],
            ['whoami', proc { [0, 'root', ''] }],
            [chef_workstation_install_cmd(sudo: false), proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'uses the commercial Chef download API when configured' do
        with_serverless_chef_platforms('1_node', download_api: :commercial) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [
              chef_workstation_install_cmd(install_sh_url: 'https://chefdownload-commercial.chef.io/install.sh?license_id=test-license-id'),
              proc { [0, '', ''] }
            ]
          ] do
            platform.setup
          end
        end
      end

      it 'resolves the license ID lazily from the configured provider' do
        provider_config = <<~RUBY
          license_id_provider = lambda { 'provider-license-id' }
          chef_download_license('1_node') do
            license_id_provider.call
          end
        RUBY
        with_serverless_chef_platforms(
          '1_node',
          license_id: nil,
          additional_config: provider_config
        ) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [
              chef_workstation_install_cmd(install_sh_url: 'https://chefdownload-community.chef.io/install.sh?license_id=provider-license-id'),
              proc { [0, '', ''] }
            ]
          ] do
            platform.setup
          end
        end
      end

      it 'does not resolve the license ID when Chef Workstation is already installed' do
        provider_config = <<~RUBY
          chef_download_license('1_node') do
            raise 'The license ID provider should not be called'
          end
        RUBY
        with_serverless_chef_platforms('1_node', license_id: nil, additional_config: provider_config) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [0, "/usr/bin/chef\n", ''] }],
            ['/usr/bin/chef --version', proc { [0, "Chef Workstation version: #{required_version}.211\n", ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'uses the CHEF_LICENSE_ID environment variable when no license is configured' do
        with_serverless_chef_platforms('1_node', license_id: nil) do |platform|
          ENV['CHEF_LICENSE_ID'] = 'env-license-id'
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [chef_workstation_install_cmd(install_sh_url: 'https://chefdownload-community.chef.io/install.sh?license_id=env-license-id'), proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'falls back to the legacy install script URL when no license is configured' do
        with_serverless_chef_platforms('1_node', license_id: nil) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }],
            ['whoami', proc { [0, 'test_user', ''] }],
            [chef_workstation_install_cmd(install_sh_url: 'https://omnitruck.chef.io/install.sh'), proc { [0, '', ''] }]
          ] do
            platform.setup
          end
        end
      end

      it 'fails with a nice message when the license ID cannot be resolved' do
        with_serverless_chef_platforms(
          '1_node',
          license_id: nil,
          additional_config: "chef_download_license '1_node' do\n  nil\nend\n"
        ) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }]
          ] do
            expect { platform.setup }.to raise_error 'Missing Chef license ID for platform 1_node. ' \
                                                     'Check the value returned by chef_download_license in hpc_config.rb (Safe entry), ' \
                                                     'or set the CHEF_LICENSE_ID environment variable.'
          end
        end
      end

      it 'fails with a nice message when an unknown download API is configured' do
        with_serverless_chef_platforms('1_node', download_api: :unknown) do |platform|
          with_cmd_runner_mocked [
            [chef_path_lookup_cmd, proc { [1, '', ''] }],
            ['/opt/chef-workstation/bin/chef --version', proc { [:command_error, '', 'bash: /opt/chef-workstation/bin/chef: No such file or directory'] }]
          ] do
            expect { platform.setup }.to raise_error 'Unknown Chef download API :unknown for platform 1_node. Supported values: community, commercial, trial.'
          end
        end
      end
    end
  end
end
