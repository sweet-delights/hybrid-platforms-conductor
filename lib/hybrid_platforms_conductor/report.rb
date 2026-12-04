require 'hybrid_platforms_conductor/logger_helpers'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor

  # Ancestor of all report plugins
  class Report < Plugin

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param platforms_handler [PlatformsHandler] Platforms handler to be used.
    # @param nodes_handler [NodesHandler] Nodes handler to be used.
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      platforms_handler: PlatformsHandler.new,
      nodes_handler: NodesHandler.new
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @platforms_handler = platforms_handler
      @nodes_handler = nodes_handler
    end

  end

end
