require 'hybrid_platforms_conductor/safe_merge'
require 'hybrid_platforms_conductor/secrets_reader'

module HybridPlatformsConductor
  module HpcPlugins
    module SecretsReader
      # Get secrets from Procs defined in the HPC configuration.
      # The proc takes the node and service as parameters and returns a Hash of secrets.
      class Config < HybridPlatformsConductor::SecretsReader
        include SafeMerge

        # Extend the Config DSL
        module ConfigDSLExtension
          # @return [Array<Hash{Symbol => Object}>] List of defined config secrets. Each info has the following properties:
          #   - nodes_selectors_stack [Array<Object>] Stack of nodes selectors impacted by this rule.
          #   - proc [Proc] The proc that returns secrets for a given node and service.
          attr_reader :config_secrets

          # Mixin initializer
          def init_config_config
            @config_secrets = []
          end

          # Set a config secrets provider from a Proc
          #
          # @yield [node, service] Code called to get the secrets for a given node and service
          # @yieldparam node [String] Node to be deployed
          # @yieldparam service [String] Service to be deployed
          # @yieldreturn [Hash] The secrets
          def secrets_from_config(&proc)
            @config_secrets << {
              nodes_selectors_stack: current_nodes_selectors_stack,
              proc: proc
            }
          end
        end

        HybridPlatformsConductor::Config.extend_config_dsl_with ConfigDSLExtension, :init_config_config

        # Return secrets for a given service to be deployed on a node.
        # [API] - This method is mandatory
        # [API] - The following API components are accessible:
        #
        # - @config [Config] Main configuration API.
        # - @cmd_runner [CmdRunner] Command Runner API.
        # - @nodes_handler [NodesHandler] Nodes handler API.
        #
        # @param node [String] Node to be deployed
        # @param service [String] Service to be deployed
        # @return [Hash] The secrets
        def secrets_for(node, service)
          secrets = {}
          @nodes_handler.select_confs_for_node(node, @config.config_secrets).each do |config_secrets_info|
            proc_secrets = config_secrets_info[:proc].call(node, service)
            conflicting_path = safe_merge(secrets, proc_secrets)
            next if conflicting_path.nil?

            raise "Secret set at path #{conflicting_path.join('->')} by a config proc for service #{service} on node #{node} " \
                  'has conflicting values (' \
                  "#{log_debug? ? "#{proc_secrets.dig(*conflicting_path)} != #{secrets.dig(*conflicting_path)}" : 'set debug for value details'})."
          end
          secrets
        end
      end
    end
  end
end
