module HybridPlatformsConductorTest
  module Helpers
    module PlatformsHandlerHelpers
      # Setup several test repositories.
      # Clean-up at the end.
      #
      # @param names [Array<String>] Name of the directories to be used
      # @param as_git [Boolean] Do we initialize those repositories as Git repositories?
      # @param initial_branch [String] Name of the initial Git branch to create (only used if as_git is true)
      # @yield [repositories] Code called with the repositories created.
      # @yieldparam repositories [Hash{String => String}] Path to the repositories, per repository name
      def with_repositories(names = [], as_git: false, initial_branch: 'master')
        repositories = names.to_h { |name| [name, "#{Dir.tmpdir}/hpc_test/#{name}"] }
        repositories.each_value do |dir|
          FileUtils.rm_rf dir
          FileUtils.mkdir_p dir
          next unless as_git

          git = Git.init(dir, initial_branch: initial_branch)
          FileUtils.touch("#{dir}/test_file")
          git.add('test_file')
          git.config_set('user.name', 'Thats Me')
          git.config_set('user.email', 'email@email.com')
          git.commit('Test commit')
          git.remote_add('origin', "https://my_remote.com/path/to/#{File.basename(dir)}.git")
        end
        begin
          yield repositories
        ensure
          repositories.each_value do |dir|
            FileUtils.rm_rf dir
          end
        end
      end

      # Setup a test repository.
      # Clean-up at the end.
      #
      # @param name [String] Name of the directory to be used
      # @param as_git [Boolean] Do we initialize those repositories as Git repositories?
      # @param initial_branch [String] Name of the initial Git branch to create (only used if as_git is true)
      # @yield [repository] Code called with the repository created.
      # @yieldparam repository [String] Path to the repository
      def with_repository(name = 'platform_repo', as_git: false, initial_branch: 'master')
        with_repositories([name], as_git: as_git, initial_branch: initial_branch) do |repositories|
          yield repositories[name]
        end
      end

      # Setup a hpc_config.rb with a given content and call code when it's ready.
      # Automatically sets the hpc_platforms env variable so that processes can then use it.
      # Clean-up at the end.
      #
      # @param content [String] hpc_config.rb's content
      # @yield [hybrid_platforms_dir] Code called with the hpc_config.rb file created.
      # @yieldparam hybrid_platforms_dir [String] The hybrid-platforms directory
      def with_platforms(content)
        with_repository('hybrid-platforms') do |hybrid_platforms_dir|
          File.write("#{hybrid_platforms_dir}/hpc_config.rb", content)
          ENV['hpc_platforms'] = hybrid_platforms_dir
          yield hybrid_platforms_dir
        end
      end

      # Instantiate a test environment with several test platforms, ready to run tests
      # Clean-up at the end.
      #
      # @param platforms_info [Hash{String => Object}] Platforms info for the test platform:
      #   - platform_type [Symbol] Name of the platform handler plugin for this platform
      #   - name [String] Optional name to give the platform [optional]
      #
      # @param as_git [Boolean] Do we initialize those repositories as Git repositories?
      # @param additional_config [String] Additional config to be added
      # @param initial_branch [String] Name of the initial Git branch to create in the repositories (only used if as_git is true)
      # @yield [repositories] Code called with the environment ready
      # @yieldparam repositories [Hash{String => String}] Path to the repositories, per repository name
      def with_test_platforms(platforms_info, as_git: false, additional_config: '', initial_branch: 'master')
        with_repositories(platforms_info.keys, as_git: as_git, initial_branch: initial_branch) do |repositories|
          platform_types = []
          with_platforms(
            repositories.map do |platform, dir|
              platform_type = platforms_info[platform].key?(:platform_type) ? platforms_info[platform][:platform_type] : :test
              platform_types << platform_type unless platform_types.include?(platform_type)
              "#{platform_type}_platform path: '#{dir}'#{", name: '#{platforms_info[platform][:name]}'" if platforms_info[platform].key?(:name)}"
            end.join("\n") + "\n#{additional_config}"
          ) do
            register_platform_handlers(platform_types.to_h do |platform_type|
              [
                platform_type,
                HybridPlatformsConductorTest::PlatformHandlerPlugins.const_get(platform_type.to_s.split('_').collect(&:capitalize).join.to_sym)
              ]
            end)
            self.test_platforms_info = platforms_info
            yield repositories
          end
        end
      end

      # Instantiate a test environment with a test platform handler, ready to run tests
      # Clean-up at the end.
      #
      # @param platform_info [Hash{Symbol => Object}] Platform info for the test platform
      # @param as_git [Boolean] Do we initialize those repositories as Git repositories?
      # @param additional_config [String] Additional config to be added
      # @param initial_branch [String] Name of the initial Git branch to create (only used if as_git is true)
      # @yield [repository] Code called with the environment ready
      # @yieldparam repository [String] Path to the repository
      def with_test_platform(platform_info, as_git: false, additional_config: '', initial_branch: 'master')
        platform_name = as_git ? 'my_remote_platform' : 'platform'
        with_test_platforms(
          { platform_name => platform_info },
          as_git: as_git,
          additional_config: additional_config,
          initial_branch: initial_branch
        ) do |repositories|
          yield repositories[platform_name]
        end
      end

      # Get a test PlatformsHandler
      #
      # @return [PlatformsHandler] PlatformsHandler on which we can do testing
      def test_platforms_handler
        @platforms_handler ||= HybridPlatformsConductor::PlatformsHandler.new logger: logger, logger_stderr: logger, config: test_config,
                                                                              cmd_runner: test_cmd_runner
        @platforms_handler
      end
    end
  end
end
