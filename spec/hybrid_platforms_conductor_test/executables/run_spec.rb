describe 'run executable' do
  # Setup a platform for run tests
  #
  # @yield [repository] Code called when the platform is setup
  # @yieldparam repository [String] Platform's repository
  def with_test_platform_for_run(&)
    with_test_platform({ nodes: { 'node1' => {}, 'node2' => {} } }, &)
  end

  it 'executes a single command on a node' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(['node1'] => [{ remote_bash: ['echo Hello'] }])
        test_actions_executor.stdout_device << "Hello\n"
        { 'node1' => [0, "Hello\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--command', 'echo Hello'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello')
      expect(stderr).to eq ''
    end
  end

  it 'executes a command file on a node' do
    with_test_platform_for_run do |repository|
      commands_file = "#{repository}/commands.txt"
      File.write(commands_file, "echo Hello1\necho Hello2\n")
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(['node1'] => [{ remote_bash: [{ file: commands_file }] }])
        test_actions_executor.stdout_device << "Hello1\nHello2\n"
        { 'node1' => [0, "Hello1\nHello2\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--command-file', commands_file
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello1')
      expect(stdout).to include('Hello2')
      expect(stderr).to eq ''
    end
  end

  it 'executes a single command on a node with timeout' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions, timeout: nil, concurrent: false, log_to_dir: 'run_logs', log_to_stdout: true|
        expect(timeout).to eq 5
        expect(actions).to eq(['node1'] => [{ remote_bash: ['echo Hello'] }])
        test_actions_executor.stdout_device << "Hello\n"
        { 'node1' => [0, "Hello\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--command', 'echo Hello', '--timeout', '5'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello')
      expect(stderr).to eq ''
    end
  end

  it 'executes a single command on a node and captures stderr correctly' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(['node1'] => [{ remote_bash: ['echo Hello 2>&1'] }])
        test_actions_executor.stderr_device << "Hello\n"
        { 'node1' => [0, '', "Hello\n"] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--command', 'echo Hello 2>&1'
      expect(exit_code).to eq 0
      expect(stdout).to eq ''
      expect(stderr).to include('Hello')
    end
  end

  it 'executes a single command on several nodes' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions, timeout: nil, concurrent: false, log_to_dir: 'run_logs', log_to_stdout: true|
        expect(concurrent).to be false
        expect(actions).to eq(%w[node1 node2] => [{ remote_bash: ['echo Hello'] }])
        test_actions_executor.stdout_device << "Hello\nHello\n"
        { 'node1' => [0, "Hello\nHello\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--node', 'node2', '--command', 'echo Hello'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello')
      expect(stderr).to eq ''
    end
  end

  it 'executes several commands' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(['node1'] => [{ remote_bash: ['echo Hello1', 'echo Hello2'] }])
        test_actions_executor.stdout_device << "Hello1\nHello2\n"
        { 'node1' => [0, "Hello1\nHello2\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--command', 'echo Hello1', '--command', 'echo Hello2'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello1')
      expect(stdout).to include('Hello2')
      expect(stderr).to eq ''
    end
  end

  it 'executes several commands and commands files ordered by arguments' do
    with_test_platform_for_run do |repository|
      commands_file_1 = "#{repository}/commands1.txt"
      File.write(commands_file_1, "echo Hello1\necho Hello2\n")
      commands_file_2 = "#{repository}/commands2.txt"
      File.write(commands_file_1, "echo Hello4\necho Hello5\n")
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(
          ['node1'] => [{ remote_bash: [
            { file: commands_file_1 },
            'echo Hello3',
            { file: commands_file_2 },
            'echo Hello6'
          ] }]
        )
        test_actions_executor.stdout_device << "Hello1\nHello2\nHello3\nHello4\nHello5\nHello6\n"
        { 'node1' => [0, "Hello1\nHello2\nHello3\nHello4\nHello5\nHello6\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--commands-file', commands_file_1, '--command', 'echo Hello3', '--commands-file',
                                      commands_file_2, '--command', 'echo Hello6'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello1')
      expect(stdout).to include('Hello2')
      expect(stdout).to include('Hello3')
      expect(stdout).to include('Hello4')
      expect(stdout).to include('Hello5')
      expect(stdout).to include('Hello6')
      expect(stderr).to eq ''
    end
  end

  it 'executes in parallel' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions, timeout: nil, concurrent: false, log_to_dir: 'run_logs', log_to_stdout: true|
        expect(concurrent).to be true
        expect(actions).to eq(%w[node1 node2] => [{ remote_bash: ['echo Hello'] }])
        test_actions_executor.stdout_device << "Hello\nHello\n"
        { 'node1' => [0, "Hello\nHello\n", ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--node', 'node2', '--command', 'echo Hello', '--parallel'
      expect(exit_code).to eq 0
      expect(stdout).to include('Hello')
      expect(stderr).to eq ''
    end
  end

  it 'executes an interactive session on a node' do
    with_test_platform_for_run do
      expect_actions_executor_runs([proc do |actions|
        expect(actions).to eq(['node1'] => [{ interactive: true }])
        { 'node1' => [0, '', ''] }
      end])
      exit_code, stdout, stderr = run 'run', '--node', 'node1', '--interactive'
      expect(exit_code).to eq 0
      expect(stdout).to eq ''
      expect(stderr).to eq ''
    end
  end

  it 'fails when neither commands nor interactive session are present' do
    with_test_platform_for_run do
      expect { run 'run', '--node', 'node1' }.to raise_error(RuntimeError, '--interactive or --command options have to be present')
    end
  end

  it 'fails when no node is specified' do
    with_test_platform_for_run do
      expect { run 'run', '--command', 'echo Hello' }.to raise_error(RuntimeError, 'No node selected. Please use --node option to set at least one.')
    end
  end
end
