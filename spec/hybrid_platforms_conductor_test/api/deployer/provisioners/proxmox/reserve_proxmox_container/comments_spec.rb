require 'hybrid_platforms_conductor/hpc_plugins/provisioner/proxmox'

describe HybridPlatformsConductor::HpcPlugins::Provisioner::Proxmox do
  context 'when checking the reserve_proxmox_container sync tool' do
    context 'when the JSON files contain comments' do
      it 'accepts comments in the configuration and creation files' do
        with_sync_node do
          mock_proxmox
          expect(call_reserve_proxmox_container(2, 1024, 1, json_comments: true)).to eq(
            pve_node: 'pve_node_name',
            vm_id: 1000,
            vm_ip: '192.168.0.100'
          )
        end
      end

      it 'accepts comments in the configuration and destruction files' do
        with_sync_node do
          mock_proxmox(
            mocked_pve_nodes: {
              'pve_node_name' => {
                lxc_containers: {
                  1042 => { status: 'running', creation_date: (Time.now - 60).utc, node: 'node', environment: 'test_env' }
                }
              }
            }
          )
          expect(call_release_proxmox_container(1042, 'node', 'test_env', json_comments: true)).to eq({ pve_node: 'pve_node_name' })
          expect_proxmox_actions_to_be [
            [:post, 'nodes/pve_node_name/lxc/1042/status/stop'],
            [:delete, 'nodes/pve_node_name/lxc/1042']
          ]
        end
      end
    end
  end
end
