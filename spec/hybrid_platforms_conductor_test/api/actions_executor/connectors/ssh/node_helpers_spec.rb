describe HybridPlatformsConductor::ActionsExecutor do
  context 'when checking connector plugin ssh' do
    context 'when checking additional helpers on prepared nodes' do
      it 'provides an SSH executable wrapping the node\'s SSH config' do
        with_test_platform_for_remote_testing do
          ssh_exec = test_connector.ssh_exec
          # The generated SSH executable is run for real: only compare the output produced by ssh itself, as the local
          # shell environment could print extra output when starting Bash (for example with a BASH_ENV script).
          expect(ssh_version_banner(`#{ssh_exec} -V 2>&1`)).to eq ssh_version_banner(`ssh -V 2>&1`)
          expect(ssh_g_options(`#{ssh_exec} -G hpc.node`)['hostname']).to eq '192.168.42.42'
          # Make sure the SSH executable uses the SSH config generated alongside it
          expect(File.read(ssh_exec)).to include("-F #{File.dirname(ssh_exec)}/ssh_config $*")
          expect(ssh_config_for(ssh_exec)).to include("Host hpc.node\n  Hostname 192.168.42.42\n")
        end
      end

      it 'provides an SSH URL that can be used by other processes to connect to this node' do
        with_test_platform_for_remote_testing do
          expect(test_connector.ssh_url).to eq 'hpc.node'
        end
      end

      it 'uses sshpass in the provided SSH executable if needed' do
        with_test_platform_for_remote_testing(password: 'PaSsWoRd') do
          ssh_exec = test_connector.ssh_exec
          expect(ssh_version_banner(`#{ssh_exec} -V 2>&1`)).to eq ssh_version_banner(`ssh -V 2>&1`)
          expect(ssh_g_options(`#{ssh_exec} -G hpc.node`)['hostname']).to eq '192.168.42.42'
          # Make sure the SSH executable uses sshpass with the password, and the SSH config generated alongside it
          expect(File.read(ssh_exec)).to include("sshpass -pPaSsWoRd ssh -F #{File.dirname(ssh_exec)}/ssh_config $*")
          expect(ssh_config_for(ssh_exec)).to include("Host hpc.node\n  Hostname 192.168.42.42\n")
          # Make sure SSH is configured to use the password for this node
          expect(ssh_config_for(ssh_exec)).to include("  PreferredAuthentications password\n")
          expect(ssh_config_for(ssh_exec)).to include("  PubkeyAuthentication no\n")
        end
      end
    end
  end
end
