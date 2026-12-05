describe 'ssh_config executable' do
  # Setup a platform for ssh_config tests
  #
  # @yield [repository] Code called when the platform is setup
  # @yieldparam repository [String] Platform's repository
  def with_test_platform_for_ssh_config(&)
    with_test_platform({ nodes: { 'node1' => {}, 'node2' => {} } }, &)
  end

  it 'dumps the SSH config without arguments' do
    with_test_platform_for_ssh_config do
      expect(test_actions_executor.connector(:ssh)).to receive(:ssh_config).with(ssh_exec: 'ssh').and_return('# SSH config')
      exit_code, stdout, stderr = run 'ssh_config'
      expect(exit_code).to eq 0
      expect(stdout).to include('# SSH config')
      expect(stderr).to eq ''
    end
  end

  it 'dumps the SSH config with an alternate SSH executable' do
    with_test_platform_for_ssh_config do
      expect(test_actions_executor.connector(:ssh)).to receive(:ssh_config).with(ssh_exec: 'my_ssh').and_return('# SSH config')
      exit_code, stdout, stderr = run 'ssh_config', '--ssh-exec', 'my_ssh'
      expect(exit_code).to eq 0
      expect(stdout).to include('# SSH config')
      expect(stderr).to eq ''
    end
  end

  it 'forces the SSH port in the generated config when asked' do
    with_mocked_ssh_version
    with_test_platform({ nodes: { 'node1' => { meta: { host_ip: '192.168.42.1' } } } }) do
      exit_code, stdout, stderr = run 'ssh_config', '--ssh-port', '2222'
      expect(exit_code).to eq 0
      expect(stdout).to include('Port 2222')
      expect(stderr).to eq ''
    end
  end

  it 'enables the ssh-rsa algorithm in the generated config when asked' do
    with_mocked_ssh_version
    with_test_platform({ nodes: { 'node1' => { meta: { host_ip: '192.168.42.1' } } } }) do
      exit_code, stdout, stderr = run 'ssh_config', '--ssh-rsa'
      expect(exit_code).to eq 0
      expect(stdout).to include('PubkeyAcceptedAlgorithms +ssh-rsa')
      expect(stderr).to eq ''
    end
  end
end
