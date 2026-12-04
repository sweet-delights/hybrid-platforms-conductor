describe HybridPlatformsConductor::Deployer do
  context 'when checking secrets_reader plugins' do
    context 'with config' do
      # Setup a platform for tests
      #
      # @param additional_config [String] Additional config
      # @param platform_info [Hash] Platform configuration
      # @yield Code called when the platform is setup
      def with_test_platform_for_config_test(
        additional_config,
        platform_info: {
          nodes: { 'node' => { services: %w[service] } },
          deployable_services: %w[service]
        },
        &
      )
        with_test_platform(
          platform_info,
          additional_config: "read_secrets_from :config\n#{additional_config}",
          &
        )
      end

      # Expect a deployment to be done with a given set of secrets
      #
      # @param expected_secrets [Hash] Secrets expected to be given to the services handler
      # @param nodes [Array<String>] Nodes to be deployed
      # @param services [Hash{String => Array<String>}] Services expected to be deployed, per node name
      def expect_secrets_to_be(expected_secrets, nodes: %w[node], services: { 'node' => %w[service] })
        expect(test_services_handler).to receive(:package).with(
          services: services,
          secrets: expected_secrets,
          local_environment: false
        ) { raise 'Abort as testing secrets is enough' }
        expect { test_deployer.deploy_on(nodes) }.to raise_error 'Abort as testing secrets is enough'
      end

      it 'gets secrets from a config proc' do
        with_test_platform_for_config_test(
          <<~EO_CONFIG
            secrets_from_config { |_node, _service| { 'secret_name' => 'secret_value' } }
          EO_CONFIG
        ) do
          expect_secrets_to_be({ 'secret_name' => 'secret_value' })
        end
      end

      it 'gives the nodes and services to the config procs' do
        with_test_platform_for_config_test(
          <<~'EO_CONFIG',
            secrets_from_config do |node, service|
              {
                "secret_from_#{node}_#{service}" => "value_from_#{node}_#{service}"
              }
            end
          EO_CONFIG
          platform_info: {
            nodes: {
              'node1' => { services: %w[service1 service2] },
              'node2' => { services: %w[service1] }
            },
            deployable_services: %w[service1 service2]
          }
        ) do
          expect_secrets_to_be(
            {
              'secret_from_node1_service1' => 'value_from_node1_service1',
              'secret_from_node1_service2' => 'value_from_node1_service2',
              'secret_from_node2_service1' => 'value_from_node2_service1'
            },
            nodes: %w[node1 node2],
            services: { 'node1' => %w[service1 service2], 'node2' => %w[service1] }
          )
        end
      end

      it 'uses config procs defined for specific nodes' do
        with_test_platform_for_config_test(
          <<~'EO_CONFIG',
            secrets_from_config { |_node, _service| { 'global_secret' => 'global_value' } }
            for_nodes('node2') do
              secrets_from_config { |node, _service| { 'node_secret' => "#{node}_value" } }
            end
          EO_CONFIG
          platform_info: {
            nodes: { 'node1' => { services: %w[service1] }, 'node2' => { services: %w[service2] } },
            deployable_services: %w[service1 service2]
          }
        ) do
          # The proc defined for node2 should not be used for node1, otherwise the values would conflict.
          expect_secrets_to_be(
            { 'global_secret' => 'global_value', 'node_secret' => 'node2_value' },
            nodes: %w[node1 node2],
            services: { 'node1' => %w[service1], 'node2' => %w[service2] }
          )
        end
      end

      it 'merges secrets from several config procs' do
        with_test_platform_for_config_test(
          <<~EO_CONFIG
            secrets_from_config { |_node, _service| { 'secret1' => 'value1', 'secret2' => 'value2' } }
            for_nodes('node') do
              secrets_from_config { |_node, _service| { 'secret2' => 'value2', 'secret3' => 'value3' } }
            end
          EO_CONFIG
        ) do
          expect_secrets_to_be({ 'secret1' => 'value1', 'secret2' => 'value2', 'secret3' => 'value3' })
        end
      end

      it 'merges nested secrets from several config procs' do
        with_test_platform_for_config_test(
          <<~EO_CONFIG
            secrets_from_config do |_node, _service|
              {
                'group1' => { 'secret1' => 'value1' },
                'group2' => { 'secret2' => 'value2' }
              }
            end
            for_nodes('node') do
              secrets_from_config do |_node, _service|
                {
                  'group2' => { 'secret2' => 'value2', 'secret3' => 'value3' }
                }
              end
            end
          EO_CONFIG
        ) do
          expect_secrets_to_be(
            {
              'group1' => { 'secret1' => 'value1' },
              'group2' => { 'secret2' => 'value2', 'secret3' => 'value3' }
            }
          )
        end
      end

      it 'gets no secrets when no config procs are defined' do
        with_test_platform_for_config_test('') do
          expect_secrets_to_be({})
        end
      end

      it 'fails in case of secrets conflicts between several config procs' do
        with_test_platform_for_config_test(
          <<~EO_CONFIG
            secrets_from_config { |_node, _service| { 'secret1' => 'value1' } }
            for_nodes('node') do
              secrets_from_config { |_node, _service| { 'secret1' => 'other_value' } }
            end
          EO_CONFIG
        ) do
          expect do
            test_deployer.deploy_on(%w[node])
          end.to raise_error 'Secret set at path secret1 by a config proc for service service on node node ' \
                             'has conflicting values (set debug for value details).'
        end
      end

      it 'fails in case of nested secrets conflicts between several config procs' do
        with_test_platform_for_config_test(
          <<~EO_CONFIG
            secrets_from_config { |_node, _service| { 'group' => { 'secret1' => 'value1' } } }
            for_nodes('node') do
              secrets_from_config { |_node, _service| { 'group' => { 'secret1' => 'other_value' } } }
            end
          EO_CONFIG
        ) do
          expect do
            test_deployer.deploy_on(%w[node])
          end.to raise_error 'Secret set at path group->secret1 by a config proc for service service on node node ' \
                             'has conflicting values (set debug for value details).'
        end
      end

      it 'declares config secrets procs in the config DSL' do
        with_platforms(
          <<~EO_CONFIG
            secrets_from_config { |_node, _service| { 'global_secret' => 'global_value' } }
            for_nodes('node2') { secrets_from_config { |_node, _service| { 'node2_secret' => 'node2_value' } } }
          EO_CONFIG
        ) do
          expect(test_config.config_secrets.size).to eq 2
          expect(test_config.config_secrets.map { |secrets_info| secrets_info[:nodes_selectors_stack] }).to eq [[], %w[node2]]
          expect(test_config.config_secrets.map { |secrets_info| secrets_info[:proc].call('node1', 'service') }).to eq [
            { 'global_secret' => 'global_value' },
            { 'node2_secret' => 'node2_value' }
          ]
        end
      end
    end
  end
end
