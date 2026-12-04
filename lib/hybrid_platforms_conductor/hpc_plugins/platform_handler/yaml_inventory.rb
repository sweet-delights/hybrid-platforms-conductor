require 'yaml'
require 'hybrid_platforms_conductor/platform_handler'

module HybridPlatformsConductor

  module HpcPlugins

    # Namespace for platform handler plugins
    module PlatformHandler

      # Basic platform handler, reading inventory and metadata from simple Yaml files.
      class YamlInventory < HybridPlatformsConductor::PlatformHandler

        # Initialize a new instance of this platform handler.
        # [API] - This method is optional.
        # [API] - @cmd_runner is accessible.
        def init
          # This method is called when initializing a new instance of this platform handler, for a given repository.
          inv_file = "#{@repository_path}/inventory.yaml"
          @inventory = File.exist?(inv_file) ? YAML.safe_load_file(inv_file) : {}
        end

        # Get the list of known nodes.
        # [API] - This method is mandatory.
        #
        # @return [Array<String>] List of node names
        def known_nodes
          @inventory.keys
        end

        # Get the metadata of a given node.
        # [API] - This method is mandatory.
        #
        # @param node [String] Node to read metadata from
        # @return [Hash{Symbol => Object}] The corresponding metadata
        def metadata_for(node)
          (@inventory[node]['metadata'] || {}).transform_keys(&:to_sym)
        end

        # Return the services for a given node
        # [API] - This method is mandatory.
        #
        # @param node [String] node to read configuration from
        # @return [Array<String>] The corresponding services
        def services_for(node)
          @inventory[node]['services'] || []
        end

        # Get the list of services we can deploy
        # [API] - This method is mandatory.
        #
        # @return [Array<String>] The corresponding services
        def deployable_services
          Dir.glob("#{@repository_path}/service_*.rb").map { |file| File.basename(file).match(/^service_(.*)\.rb$/)[1] }
        end

        # Get the list of actions to perform to deploy on a given node.
        # Those actions can be executed in parallel with other deployments on other nodes. They must be thread safe.
        # [API] - This method is mandatory.
        # [API] - @cmd_runner is accessible.
        # [API] - @actions_executor is accessible.
        #
        # @param node [String] Node to deploy on
        # @param service [String] Service to be deployed
        # @param use_why_run [Boolean] Do we use a why-run mode?
        # @return [Array<Hash{Symbol => Object}>] List of actions to be done
        def actions_to_deploy_on(node, service, use_why_run: true)
          # Load the check and deploy methods in a temporary class for encapsulation
          service_file = "#{@repository_path}/service_#{service}.rb"
          Class.new do

            include LoggerHelpers

            #
            # @param platform_handler [PlatformHandler] PlatformHandler needing this service to be deployed
            # @param logger [Logger] Logger to be used
            # @param logger_stderr [Logger] Logger to be used for stderr
            # @param config [Config] Config to be used.
            # @param nodes_handler [NodesHandler] NodesHandler to be used
            # @param cmd_runner [CmdRunner] CmdRunner to be used
            def initialize(
              platform_handler,
              logger: Logger.new($stdout),
              logger_stderr: Logger.new($stderr),
              config: Config.new,
              nodes_handler: NodesHandler.new,
              cmd_runner: CmdRunner.new
            )
              super
              init_loggers(logger, logger_stderr)
              @platform_handler = platform_handler
              @config = config
              @nodes_handler = nodes_handler
              @cmd_runner = cmd_runner
            end

            class_eval(File.read(service_file))

          end.new(
            self,
            logger: @logger,
            logger_stderr: @logger_stderr,
            config: @config,
            nodes_handler: @nodes_handler,
            cmd_runner: @cmd_runner
          ).send(use_why_run ? :check : :deploy, node)
        end

        # Parse stdout and stderr of a given deploy run and get the list of tasks with their status
        # [API] - This method is mandatory.
        #
        # @param _stdout [String] stdout to be parsed
        # @param _stderr [String] stderr to be parsed
        # @return [Array<Hash{Symbol => Object}>] List of task properties. The following properties should be returned, among free ones:
        #   - name [String] Task name
        #   - status [Symbol] Task status. Should be one of:
        #     - :changed The task has been changed
        #     - :identical The task has not been changed
        #   - diffs [String] Differences, if any
        def parse_deploy_output(_stdout, _stderr)
          []
        end

      end

    end

  end

end
