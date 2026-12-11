describe HybridPlatformsConductor::HpcPlugins::PlatformHandler::ServerlessChef do
  context 'when checking setup' do
    # The required Chef Workstation version of the test repositories
    let(:required_version) { '21.5' }

    # Get the command installing the required Chef Workstation version
    #
    # @param sudo [Boolean] Do we expect the installation to be run as root through sudo?
    # @return [String] The expected installation command
    def chef_workstation_install_cmd(sudo: true)
      "curl -L https://omnitruck.chef.io/install.sh | #{'sudo ' if sudo}bash -s -- -P chef-workstation -v 21.5"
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
    end
  end
end
