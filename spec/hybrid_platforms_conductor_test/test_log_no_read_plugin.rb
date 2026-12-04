module HybridPlatformsConductorTest

  # Test log without reading actions
  class TestLogNoReadPlugin < HybridPlatformsConductor::Log

    class << self

      attr_accessor :calls

    end

    # Get actions to save logs
    # [API] - This method is mandatory.
    # [API] - The following API components are accessible:
    #
    # - @config [Config] Main configuration API.
    # - @nodes_handler [NodesHandler] Nodes handler API.
    # - @actions_executor [ActionsExecutor] Actions executor API.
    #
    # @param node [String] Node for which logs are being saved
    # @param services [Array<String>] The list of services that have been deployed on this node
    # @param deployment_info [Hash{Symbol => Object}] Additional information to attach to the logs
    # @param exit_status [Integer, Symbol] Exit status of the deployment
    # @param stdout [String] Deployment's stdout
    # @param stderr [String] Deployment's stderr
    # @return [Array<Hash{Symbol => Object}>] List of actions to be done
    def actions_to_save_logs(node, services, deployment_info, exit_status, stdout, stderr)
      TestLogNoReadPlugin.calls << {
        method: :actions_to_save_logs,
        node: node,
        services: services,
        # Don't store the date
        deployment_info: deployment_info.except(:date),
        exit_status: exit_status,
        stdout: stdout,
        stderr: stderr
      }
      [{ bash: "echo Save test logs to #{node}" }]
    end

    # Get deployment logs from a node.
    # This method can use the result of actions previously run to read logs, as returned by the actions_to_read_logs method.
    # [API] - This method is mandatory.
    # [API] - The following API components are accessible:
    #
    # - @config [Config] Main configuration API.
    # - @nodes_handler [NodesHandler] Nodes handler API.
    # - @actions_executor [ActionsExecutor] Actions executor API.
    #
    # @param node [String] The node we want deployment logs from
    # @param exit_status [Integer, Symbol, nil] Exit status of actions to read logs, or nil if no action was returned by actions_to_read_logs
    # @param stdout [String, nil] stdout of actions to read logs, or nil if no action was returned by actions_to_read_logs
    # @param stderr [String, nil] stderr of actions to read logs, or nil if no action was returned by actions_to_read_logs
    # @return [Hash{Symbol => Object}] Deployment log information:
    #   - error [String] Error string in case deployment logs could not be retrieved. If set then further properties will be ignored. [optional]
    #   - services [Array<String>] List of services deployed on the node
    #   - deployment_info [Hash{Symbol => Object}] Deployment metadata
    #   - exit_status [Integer, Symbol] Deployment exit status
    #   - stdout [String] Deployment stdout
    #   - stderr [String] Deployment stderr
    def logs_for(node, exit_status, stdout, stderr)
      TestLogNoReadPlugin.calls << {
        method: :logs_for,
        node: node,
        exit_status: exit_status,
        stdout: stdout,
        stderr: stderr
      }
      {
        services: %w[unknown],
        deployment_info: {
          user: 'test_user'
        },
        exit_status: 666,
        stdout: 'Deployment test stdout',
        stderr: 'Deployment test stderr'
      }
    end

  end

end
