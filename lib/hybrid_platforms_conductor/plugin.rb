module HybridPlatformsConductor

  # Base class for all plugins
  class Plugin

    include LoggerHelpers

    class << self

      include LoggerHelpers

      # Class loggers
      attr_accessor :logger, :logger_stderr

      # Are dependencies met before using this plugin?
      # This method can be overriden by any plugin
      #
      # @return [Boolean] Are dependencies met before using this plugin?
      def valid?
        true
      end

      # Extend the config DSL used when parsing the hpc_config.rb file with a given Mixin.
      # This can be used by any plugin to add plugin-specific configuration in the hpc_config.rb file.
      #
      # @param mixin [Module] Mixin to add to the Platforms DSL
      # @param init_method [Symbol, nil] The initializer method of this Mixin, or nil if none
      def extend_config_dsl_with(mixin, init_method = nil)
        Config.extend_config_dsl_with(mixin, init_method)
      end

    end

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    def initialize(
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new
    )
      init_loggers(logger, logger_stderr)
      @config = config
    end

  end

end
