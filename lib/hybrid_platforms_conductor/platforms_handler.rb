require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/platform_handler'

module HybridPlatformsConductor
  # Provide an API to access information given by Platform Handlers
  class PlatformsHandler
    # Add some config DSL
    module ConfigDSLExtension
      # List of platforms repository directories and their associated info, per platform type
      #   Hash\\{Symbol => Hash{String => Hash{Symbol => Object}}}
      attr_reader :platforms_info

      # Mixin initializer
      def init_platforms_handler
        @platforms_info = {}
        # Directory in which platforms are cloned
        @git_platforms_dir = "#{@hybrid_platforms_dir}/cloned_platforms"
      end
    end
    Config.extend_config_dsl_with ConfigDSLExtension, :init_platforms_handler

    include LoggerHelpers

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param cmd_runner [CmdRunner] Command executor to be used.
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new
    )
      init_loggers(logger, logger_stderr)
      @config = config
      @cmd_runner = cmd_runner
      @platform_types = Plugins.new(:platform_handler, logger: @logger, logger_stderr: @logger_stderr)
      # Keep a list of instantiated platform handlers per platform type
      # Hash{Symbol => Array<PlatformHandler>}
      @platform_handlers = {}
      # Read all platforms from the config
      @config.platforms_info.each do |platform_type, repositories_info|
        repositories_info.each do |repository_path, repository_info|
          platform_handler = @platform_types[platform_type].new(
            platform_type,
            repository_path,
            logger: @logger,
            logger_stderr: @logger_stderr,
            config: @config,
            cmd_runner: @cmd_runner,
            name: repository_info[:name]
          )
          # Check that this platform has unique name
          raise "Platform name #{platform_handler.name} is declared several times." if @platform_handlers.values.flatten.any? do |known_platform|
            known_platform.name == platform_handler.name
          end

          @platform_handlers[platform_type] = [] unless @platform_handlers.key?(platform_type)
          @platform_handlers[platform_type] << platform_handler
        end
      end
    end

    # The list of registered platform handler classes, per platform type.
    #
    # @return [Hash{Symbol => Class}] The list of registered platform handler classes, per platform type.
    def platform_types
      @platform_types.to_hash
    end

    # Get the list of known platforms
    #
    # @param platform_type [Symbol, nil] Filter only platforms of a given platform type, or nil for all platforms
    # @return [Array<PlatformHandler>] List of platform handlers
    def known_platforms(platform_type: nil)
      (platform_type.nil? ? @platform_handlers.keys : [platform_type]).map { |search_platform_type| @platform_handlers[search_platform_type] || [] }.flatten
    end

    # Return the platform handler for a given platform name
    #
    # @param platform_name [String] The platform name
    # @return [PlatformHandler, nil] Corresponding platform handler, or nil if none
    def platform(platform_name)
      @platform_handlers.values.flatten.find { |known_platform| known_platform.name == platform_name }
    end

    # Inject dependencies that can't be set at initialization time.
    # This is due to the fact that a PlatformHandler is a single plugin handling both inventory and services from a single repository.
    # If we split those plugins into an inventory-type plugin and service-type plugin, each part could be initialized without having cyclic dependencies.
    # The inventory-type part does not need NodesHandler nor ActionsExecutor (as it would be used by NodesHandler).
    # The service-type part would use NodesHandler and ActionsExecutor given to its initializer.
    # TODO: Split this plugin type in 2 to avoid this late dependency injection.
    #
    # @param nodes_handler [NodesHandler] Nodes handler to be used.
    # @param actions_executor [ActionsExecutor] Actions Executor to be used.
    def inject_dependencies(
      nodes_handler: NodesHandler.new,
      actions_executor: ActionsExecutor.new
    )
      @nodes_handler = nodes_handler
      @actions_executor = actions_executor
      @platform_handlers.values.flatten.each do |platform|
        platform.nodes_handler = @nodes_handler
        platform.actions_executor = @actions_executor
      end
    end
  end
end
