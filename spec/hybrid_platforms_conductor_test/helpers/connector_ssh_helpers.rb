module HybridPlatformsConductorTest
  module Helpers
    module ConnectorSshHelpers
      # Output of `ssh -V 2>&1` mocked by default, so that tests don't depend on the local SSH installation
      MOCKED_SSH_VERSION_OUTPUT = "OpenSSH_9.8p1 Debian-10+deb9u7, OpenSSL 1.0.2u  20 Dec 2019\n"

      # Mock the SSH version detection done by the SSH connector, so that tests don't depend on the local SSH installation.
      # Only the 'ssh -V 2>&1' command is mocked: other commands are still run as usual, and can still be fully mocked using with_cmd_runner_mocked.
      #
      # @param version_output [String] The output to be mocked for 'ssh -V 2>&1'
      def with_mocked_ssh_version(version_output = MOCKED_SSH_VERSION_OUTPUT)
        allow(test_cmd_runner).to receive(:run_cmd).and_wrap_original do |
          original_run_cmd,
          cmd,
          log_to_file: nil,
          log_to_stdout: true,
          log_stdout_to_io: nil,
          log_stderr_to_io: nil,
          expected_code: 0,
          timeout: nil,
          no_exception: false,
          force_bash: false
        |
          if cmd.to_s == 'ssh -V 2>&1'
            [0, version_output, '']
          else
            original_run_cmd.call(
              cmd,
              log_to_file: log_to_file,
              log_to_stdout: log_to_stdout,
              log_stdout_to_io: log_stdout_to_io,
              log_stderr_to_io: log_stderr_to_io,
              expected_code: expected_code,
              timeout: timeout,
              no_exception: no_exception,
              force_bash: force_bash
            )
          end
        end
      end

      # Get the OpenSSH version banner from the output of a `ssh -V` command.
      # Some tests run the generated SSH executable for real. As the local shell environment could print extra output
      # when starting Bash (for example when a BASH_ENV script is configured), only compare what ssh itself outputs.
      #
      # @param output [String] Output of a `ssh -V 2>&1` command
      # @return [String, nil] The OpenSSH version banner, or nil if none was found
      def ssh_version_banner(output)
        output.lines.map(&:strip).find { |line| line.start_with?('OpenSSH_') }
      end

      # Get the options resolved by a `ssh -G` command, given its output.
      # As for ssh_version_banner, only the lines that are valid SSH options are taken into account, so that extra
      # output coming from the local shell environment does not interfere.
      #
      # @param output [String] Output of a `ssh -G` command
      # @return [Hash{String => String}] The resolved options, per lowercase option name (the first value wins, as for SSH configs)
      def ssh_g_options(output)
        output.lines.each_with_object({}) do |line, options|
          option_name, option_value = line.strip.split(/\s+/, 2)
          next if option_name.nil? || option_value.nil? || !option_name.match?(/\A[a-z]+\z/) || options.key?(option_name)

          options[option_name] = option_value
        end
      end

      # Get the content of the SSH config generated alongside a given SSH executable.
      #
      # @param ssh_exec [String] Path to a generated SSH executable
      # @return [String] The content of the corresponding SSH config
      def ssh_config_for(ssh_exec)
        File.read("#{File.dirname(ssh_exec)}/ssh_config")
      end

      # Get expected commands for SSH connections established for a given set of nodes.
      # Those expected commands are meant to be directed and mocked by CmdRunner.
      #
      # @param nodes_connections [Hash{String => Hash{Symbol => Object}}] Nodes' connections info, per node name:
      #   - connection [String] Connection string (fqdn, IP...) used by SSH
      #   - ip [String] IP used by SSH (can be different from connection in case of transformed SSH) [default: connection]
      #   - port [Integer] SSH port used [default: 22]
      #   - user [String] User used by SSH
      #   - times [Integer] Number of times this connection should be used [default: 1]
      #   - control_master_create_error [String, nil] Error to simulate during the SSH ControlMaster creation, or nil for none [default: nil]
      #
      # @param with_control_master_create [Boolean] Do we create the control master?
      # @param with_control_master_create_optional [Boolean] If true, then consider the ControlMaster creation to be optional
      # @param with_control_master_check [Boolean] Do we check the control master?
      # @param with_control_master_destroy [Boolean] Do we destroy the control master?
      # @param with_control_master_destroy_optional [Boolean] If true, then consider the ControlMaster destruction to be optional
      # @param with_control_master_destroy_exit_status [Integer] Exit status to be mocked when destroying the control master
      # @param with_strict_host_key_checking [Boolean] Do we use strict host key checking?
      # @param with_batch_mode [Boolean] Do we use BatchMode when creating the control master?
      # @param with_session_exec [Boolean] Do we use Sessien Exec capabilities when creating the control master?
      # @return [Array<Array>] The expected commands that should be used, and their corresponding mocked code and options
      def ssh_expected_commands_for(
        nodes_connections,
        with_control_master_create: true,
        with_control_master_create_optional: false,
        with_control_master_check: false,
        with_control_master_destroy: true,
        with_control_master_destroy_optional: false,
        with_control_master_destroy_exit_status: 1,
        with_strict_host_key_checking: true,
        with_batch_mode: true,
        with_session_exec: true
      )
        nodes_connections.map do |node, node_connection_info|
          node_connection_info[:times] = 1 unless node_connection_info.key?(:times)
          node_connection_info[:port] = 22 unless node_connection_info.key?(:port)
          ssh_commands_once = []
          ssh_commands_per_connection = []
          if with_strict_host_key_checking
            ip = node_connection_info[:ip] || node_connection_info[:connection]
            ssh_commands_once.push(
              [
                "ssh-keyscan -p #{node_connection_info[:port]} #{ip}",
                proc { [0, "#{ip} ssh-rsa fake_host_key_for_#{ip}", ''] }
              ]
            )
          end
          if with_control_master_create
            control_master_created = false
            ssh_commands_per_connection << [
              if with_session_exec
                %r{^.+/ssh #{'-o BatchMode=yes ' if with_batch_mode}-o ControlMaster=yes -o ControlPersist=yes hpc\.#{Regexp.escape(node)} true$}
              else
                unless ENV['hpc_interactive'] == 'false'
                  # Mock the user hitting enter as the Control Master will be created in another thread and the main thread waits for user input.
                  expect($stdin).to receive(:gets) do
                    # We have to wait for the Control Master creation thread to actually create the Control Master before hitting Enter.
                    sleep 0.1 until control_master_created
                    "\n"
                  end
                end
                %r{^xterm -e '.+/ssh -o ControlMaster=yes -o ControlPersist=yes hpc\.#{Regexp.escape(node)}'$}
              end,
              proc do
                control_file = test_actions_executor.connector(:ssh).send(:control_master_file, node_connection_info[:connection],
                                                                          node_connection_info[:port].to_s, node_connection_info[:user])
                # Fail if the ControlMaster file already exists, as would SSH do if the file is stalled
                if File.exist?(control_file)
                  [255, '', "Control file #{control_file} already exists"]
                elsif node_connection_info[:control_master_create_error].nil?
                  # Really touch a fake control file, as ssh connector checks for its existence
                  File.write(control_file, '')
                  control_master_created = true
                  # If there is no Session Exec, this is done in a separate thread.
                  # So keep it alive until the user wants to stop it (which is done using an ssh -O exit command).
                  loop { sleep 0.1 } unless with_session_exec
                  [0, '', '']
                else
                  [255, '', node_connection_info[:control_master_create_error]]
                end
              end,
              { optional: with_control_master_create_optional }
            ]
          end
          if with_control_master_check
            ssh_commands_per_connection << [
              %r{^.+/ssh -O check hpc\.#{Regexp.escape(node)}$},
              proc { [0, '', ''] }
            ]
          end
          if with_control_master_destroy
            ssh_commands_per_connection << [
              %r{^.+/ssh -O exit hpc\.#{Regexp.escape(node)} 2>&1 \| grep -v 'Exit request sent\.'$},
              proc do |_cmd, expected_code:, **_opts|
                # Closing an SSH control socket can return 0 or 1, depending on whether pipefail is set in the environment.
                # Make sure the connector accepts both.
                expect(expected_code).to eq([0, 1])
                # Really mock the control file deletion
                File.unlink(test_actions_executor.connector(:ssh).send(:control_master_file, node_connection_info[:connection],
                                                                       node_connection_info[:port].to_s, node_connection_info[:user]))
                [with_control_master_destroy_exit_status, '', '']
              end,
              { optional: with_control_master_destroy_optional }
            ]
          end
          ssh_commands_once + (ssh_commands_per_connection * node_connection_info[:times])
        end.flatten(1)
      end

      # Return the connector to be tested
      #
      # @return [Connector] Connector to be tested
      def test_connector
        test_actions_executor.connector(:ssh)
      end

      # Get a test platform and the connector prepared the same way Actions Executor does before calling remote_* methods
      #
      # @param expected_cmds [Array<Array(String, Regexp, Proc)>] The expected commands that should be used, and their corresponding mocked code
      # @param expected_stdout [String] Expected stdout after client code execution
      # @param expected_stderr [String] Expected stderr after client code execution
      # @param timeout [Integer, nil] Timeout to prepare the connector for
      # @param password [String, nil] Password to set for the node, or nil for none
      # @param additional_config [String] Additional config
      # @param session_exec [Boolean] Do we mock a node having an SSH connection accepting Session Exec?
      # @yield Client code to execute testing
      def with_test_platform_for_remote_testing(
        expected_cmds: [],
        expected_stdout: '',
        expected_stderr: '',
        timeout: nil,
        password: nil,
        additional_config: '',
        session_exec: true
      )
        with_test_platform(
          { nodes: { 'node' => { meta: { host_ip: '192.168.42.42', ssh_session_exec: session_exec } } } },
          additional_config: additional_config
        ) do
          with_cmd_runner_mocked(
            [
              ['which env', proc { [0, "/usr/bin/env\n", ''] }],
              ['ssh -V 2>&1', proc { [0, MOCKED_SSH_VERSION_OUTPUT, ''] }]
            ] +
              (password ? [['sshpass -V', proc { [0, "sshpass 1.06\n", ''] }]] : []) +
              ssh_expected_commands_for(
                { 'node' => { connection: '192.168.42.42', user: 'test_user' } },
                with_batch_mode: password.nil?,
                with_session_exec: session_exec
              ) +
              expected_cmds
          ) do
            test_connector.ssh_user = 'test_user'
            test_connector.passwords['node'] = password if password
            test_connector.with_connection_to(['node']) do
              stdout = ''
              stderr = ''
              test_connector.prepare_for('node', timeout, stdout, stderr)
              yield
              expect(stdout).to eq expected_stdout
              expect(stderr).to eq expected_stderr
            end
          end
        end
      end
    end
  end
end
