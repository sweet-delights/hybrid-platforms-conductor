require 'hybrid_platforms_conductor/hpc_plugins/platform_handler/serverless_chef'

module HybridPlatformsConductorTest
  module Helpers
    module ServerlessChefHelpers
      # Get the command used by the platform handler to resolve the chef executable from the PATH.
      # It is run through bash as command is a shell builtin.
      #
      # @return [String] The command resolving the chef executable from the PATH
      def chef_path_lookup_cmd
        'bash -c "command -v chef"'
      end

      # Setup a platforms config using test repository names
      #
      # @param names [String, Hash{String => String}] The test repository name (taken from the repositories/ folder),
      #   or a Hash of names and their corresponding test repository source name
      # @param additional_config [String] Additional config to append after the platform declaration
      # @param as_git [Boolean] Should we initialize the repository as a git repo?
      # @param license_id [String, nil] Chef license ID to register for each platform, or nil to not register any
      # @param download_api [Symbol, nil] Chef download API to register for each platform, or nil to use the default
      # @yield [platform, repository, repositories] Code called when repository is setup
      #   If there was only 1 repository:
      # @yieldparam platform [PlatformHandler] The platform handler to be tested
      # @yieldparam repository [String] Repository path
      #   If there was multiple repositories:
      # @yieldparam repositories [Hash{PlatformHandler => String}] Set of repositories, per platform handler
      def with_serverless_chef_platforms(names, additional_config: '', as_git: false, license_id: 'test-license-id', download_api: nil)
        names = { names => names } unless names.is_a?(Hash)
        with_repositories(names.keys, as_git: as_git) do |repositories|
          repositories.each do |name, repository|
            # Copy the content of the test repository in the temporary one
            FileUtils.cp_r "#{__dir__}/../serverless_chef_repositories/#{names[name]}/.", repository
            # Make sure the test repository does not depend on the line endings of the local checkout: a checkout using
            # CRLF (for example on Windows with core.autocrlf) would change the recipes parsing results.
            normalize_line_endings(repository)
          end
          license_config =
            if license_id.nil?
              ''
            else
              names.keys.map do |name|
                options = ["license_id: #{license_id.inspect}"]
                options << "download_api: #{download_api.inspect}" unless download_api.nil?
                "chef_download_license '#{name}', #{options.join(', ')}\n"
              end.join
            end
          with_platforms(
            repositories.values.map { |repository| "serverless_chef_platform path: '#{repository}'\n" }.join + license_config + additional_config
          ) do
            repositories = names.keys.to_h do |name|
              [
                test_platforms_handler.platform(name),
                repositories[name]
              ]
            end
            test_platforms_handler.inject_dependencies(
              nodes_handler: test_nodes_handler,
              actions_executor: test_actions_executor
            )
            if repositories.size == 1
              yield(*repositories.first)
            else
              yield repositories
            end
          end
        end
      end
    end
  end
end
