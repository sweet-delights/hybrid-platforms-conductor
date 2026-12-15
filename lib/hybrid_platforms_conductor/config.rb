require 'cleanroom'
require 'git'
require 'ice_cube'
require 'active_support/core_ext/module'

module HybridPlatformsConductor
  # Object used to access the whole configuration
  class Config
    include Cleanroom
    include LoggerHelpers

    # Components that extend this Config's DSL with their own configuration properties.
    # They have to be loaded before any Config instance is created, so that their mixins and initializers are registered.
    DSL_EXTENDERS = %i[Credentials NodesHandler PlatformsHandler Deployer]

    class << self
      # @return [Array<Symbol>] List of mixin initializers to call
      attr_accessor :mixin_initializers

      # Extend the config DSL used when parsing the hpc_config.rb file with a given Mixin.
      # This can be used by any plugin to add plugin-specific configuration in the hpc_config.rb file.
      #
      # @param mixin [Module] Mixin to add to the Platforms DSL
      # @param init_method [Symbol, nil] The initializer method of this Mixin, or nil if none
      def extend_config_dsl_with(mixin, init_method = nil)
        include mixin

        @mixin_initializers << init_method unless init_method.nil?
        mixin.instance_methods.each do |method_name|
          expose method_name unless method_name == init_method
        end
      end
    end
    @mixin_initializers = []

    expose :log_debug?

    # Directory of the definition of the platforms
    #   String
    attr_reader :hybrid_platforms_dir

    expose :hybrid_platforms_dir

    # @return [Array<Hash{Symbol => Object}>] List of expected failures info. Each info has the following properties:
    #   - nodes_selectors_stack [Array<Object>] Stack of nodes selectors impacted by this expected failure
    #   - tests [Array<Symbol>] List of tests impacted by this expected failre
    #   - reason [String] Reason for this expected failure
    attr_reader :expected_failures

    # @return [Array<Hash{Symbol => Object}>] List of deployment schedules. Each info has the following properties:
    #   - nodes_selectors_stack [Array<Object>] Stack of nodes selectors impacted by this rule
    #   - schedule [IceCube::Schedule] The deployment schedule
    attr_reader :deployment_schedules

    #
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    def initialize(logger: Logger.new($stdout), logger_stderr: Logger.new($stderr))
      init_loggers(logger, logger_stderr)
      # Make sure the components extending our DSL are loaded before applying their configuration mixins
      DSL_EXTENDERS.each { |extender| HybridPlatformsConductor.const_get(extender) }
      @hybrid_platforms_dir = File.expand_path(ENV['hpc_platforms'].nil? ? '.' : ENV['hpc_platforms'])
      # Stack of the nodes selectors scopes
      # Array<Object>
      @nodes_selectors_stack = []
      # List of OS image directories, per image name
      # Hash{Symbol => String}
      @os_images = {}
      # Plugin ID of the tests provisioner
      # Symbol
      @tests_provisioner = :docker
      # List of expected failures info. Each info has the following properties:
      #
      # - nodes_selectors_stack [Array<Object>] Stack of nodes selectors impacted by this expected failure
      # - tests [Array<Symbol>] List of tests impacted by this expected failre
      # - reason [String] Reason for this expected failure
      #   Array<Hash, Symbol, Object>
      @expected_failures = []
      # List of deployment schedules. Each info has the following properties:
      #
      # - nodes_selectors_stack [Array<Object>] Stack of nodes selectors impacted by this rule
      # - schedule [IceCube::Schedule] The deployment schedule
      @deployment_schedules = []
      # Make sure plugins can decorate our DSL with their owns additions as well
      # Therefore we parse all possible plugin types
      Dir.glob("#{__dir__}/hpc_plugins/*").each do |plugin_dir|
        Plugins.new(File.basename(plugin_dir).to_sym, logger: @logger, logger_stderr: @logger_stderr)
      end
      # Call initializers if needed
      Config.mixin_initializers.each do |mixin_init_method|
        send(mixin_init_method)
      end
      include_config_from "#{@hybrid_platforms_dir}/hpc_config.rb"
    end

    # Include configuration from a DSL config file
    #
    # @param dsl_file [String] Path to the DSL file
    def include_config_from(dsl_file)
      log_debug "Include config from #{dsl_file}"
      evaluate_file(dsl_file)
    end
    expose :include_config_from

    # Register a new OS image
    #
    # @param image [Symbol] Name of the Docker image
    # @param dir [String] Directory containing the Dockerfile defining the image
    def os_image(image, dir)
      raise "OS image #{image} already defined to #{@os_images[image]}" if @os_images.key?(image)

      @os_images[image] = dir
    end
    expose :os_image

    # Set which provisioner should be used for tests
    #
    # @param provisioner [Symbol] Plugin ID of the provisioner to be used for tests
    def tests_provisioner(provisioner)
      @tests_provisioner = provisioner
    end
    expose :tests_provisioner

    # Limit the scope of configuration to a given set of nodes
    #
    # @param nodes_selectors [Object] Nodes selectors, as defined by the NodesHandler#select_nodes method (check its signature for details)
    #   Proc: DSL code called in the context of those selected nodes
    def for_nodes(nodes_selectors)
      @nodes_selectors_stack << nodes_selectors
      begin
        yield
      ensure
        @nodes_selectors_stack.pop
      end
    end
    expose :for_nodes

    # Mark some tests as expected failures.
    #
    # @param tests [Symbol, Array<Symbol>] List of tests expected to fail.
    # @param reason [String] Descriptive reason for the failure
    def expect_tests_to_fail(tests, reason)
      @expected_failures << {
        tests: tests.is_a?(Array) ? tests : [tests],
        nodes_selectors_stack: current_nodes_selectors_stack,
        reason: reason
      }
    end
    expose :expect_tests_to_fail

    # Set a deployment schedule
    #
    # @param schedule [IceCube::Schedule] The deployment schedule
    def deployment_schedule(schedule)
      @deployment_schedules << {
        schedule: schedule,
        nodes_selectors_stack: current_nodes_selectors_stack
      }
    end
    expose :deployment_schedule

    # Helper to get a daily schedule at a given time
    #
    # @param time [String] Time (UTC) for the daily schedule
    # @param duration [Integer] Number of seconds of duration
    # @return [IceCube::Schedule] Corresponding schedule
    def daily_at(time, duration: 3000)
      IceCube::Schedule.new(Time.parse("2020-01-01 #{time} UTC"), duration: duration) do |s|
        s.add_recurrence_rule(IceCube::Rule.daily)
      end
    end
    expose :daily_at

    # Helper to get a weekly schedule at a given day and time
    #
    # @param days [Symbol, Array<Symbol>] Days for the weekly schedule (see IceCube::Rule documentation to know day names)
    # @param time [String] Time (UTC) for the weekly schedule
    # @param duration [Integer] Number of seconds of duration
    # @return [IceCube::Schedule] Corresponding schedule
    def weekly_at(days, time, duration: 3000)
      days = [days] unless days.is_a?(Array)
      IceCube::Schedule.new(Time.parse("2020-01-01 #{time} UTC"), duration: duration) do |s|
        s.add_recurrence_rule(IceCube::Rule.weekly.day(*days))
      end
    end
    expose :weekly_at

    # Get the current nodes selector stack.
    #
    # @return [Array<Object>] Nodes selectors stack
    def current_nodes_selectors_stack
      @nodes_selectors_stack.clone
    end

    # Get the list of known Docker images
    #
    # @return [Array<Symbol>] List of known Docker images
    def known_os_images
      @os_images.keys
    end

    # Get the directory containing a Docker image
    #
    # @param image [Symbol] Image name
    # @return [String] Directory containing the Dockerfile of the image
    def os_image_dir(image)
      @os_images[image]
    end

    # Name of the provisioner to be used for tests
    #
    # @return [Symbol] Provisioner to be used for tests
    def tests_provisioner_id
      @tests_provisioner
    end
  end
end
