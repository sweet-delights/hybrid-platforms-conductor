require 'json'
require 'hybrid_platforms_conductor/plugin'

module HybridPlatformsConductor
  # Common ancestor to any platform handler
  class PlatformHandler < Plugin
    # Make it so that we can sort lists of platforms
    include Comparable

    # Callback called when a subclass inherits this class.
    #
    # @param subclass [Class] The inheriting class
    def self.inherited(subclass)
      # Make sure we define automatically a helper for such a platform
      mixin = Module.new
      platform_type = subclass.name.split('::').last.gsub(/([a-z\d])([A-Z\d])/, '\1_\2').downcase.to_sym
      mixin.define_method(:"#{platform_type}_platform") do |path: nil, git: nil, branch: 'master', name: nil, &platform_config_code|
        repository_path =
          if !path.nil?
            path
          elsif !git.nil?
            # Clone in a local repository
            local_repository_path = "#{@git_platforms_dir}/#{name.nil? ? File.basename(git)[0..(-File.extname(git).size - 1)] : name}"
            unless File.exist?(local_repository_path)
              branch = "refs/heads/#{branch}" unless branch.include?('/')
              local_ref = "refs/remotes/origin/#{branch.split('/').last}"
              section "Cloning #{git} (#{branch} => #{local_ref}) into #{local_repository_path}" do
                git_repo = Git.init(local_repository_path)
                git_repo.add_remote('origin', git).fetch(ref: "#{branch}:#{local_ref}")
                git_repo.checkout local_ref
              end
            end
            local_repository_path
          else
            raise 'The platform has to be defined with either a path or a git URL'
          end
        @platforms_info[platform_type] = {} unless @platforms_info.key?(platform_type)
        raise "Platform repository path #{repository_path} is declared several times." if @platforms_info.values.any? do |known_platforms_info|
          known_platforms_info.key?(repository_path)
        end

        @platforms_info[platform_type][repository_path] = name.nil? ? {} : { name: name }
        platform_config_code&.call(repository_path)
      end
      # Register this new mixin in the Config DSL
      extend_config_dsl_with(mixin)
      super
    end

    # Repository path
    #   String
    attr_reader :repository_path

    # Platform type
    #   Symbol
    attr_reader :platform_type

    # Before deploying, need to set some components in case the plugins need them
    attr_accessor :nodes_handler, :actions_executor

    #
    # @param platform_type [Symbol] Platform type
    # @param repository_path [String] Repository path
    # @param logger [Logger] Logger to be used
    # @param logger_stderr [Logger] Logger to be used for stderr
    # @param config [Config] Config to be used.
    # @param cmd_runner [CmdRunner] Command executor to be used.
    # @param name [String, nil] Platform name, or nil for defaults (based on path or git remote)
    def initialize(
      platform_type,
      repository_path,
      logger: Logger.new($stdout),
      logger_stderr: Logger.new($stderr),
      config: Config.new,
      cmd_runner: CmdRunner.new,
      name: nil
    )
      super(logger: logger, logger_stderr: logger_stderr, config: config)
      @platform_type = platform_type
      @repository_path = repository_path
      @cmd_runner = cmd_runner
      @name = name
      init if respond_to?(:init)
    end

    # Return the name of the platform
    #
    # @return [String] Name of the platform
    def name
      info[:repo_name]
    end

    # Get the list of impacted nodes and services from a files diff.
    # [API] - This is the default implementation, and is meant to be overriden by Platform Handlers.
    #
    # @param _files_diffs [Hash{String => Hash{Symbol => Object}}] List of diffs info, per file name having a diff. Diffs info have the following properties:
    #   - moved_to [String] The new file path, in case it has been moved [optional]
    #   - diff [String] The diff content
    #
    # @return [Array<Array(Array<String>, Array<String>, Boolean)>] The list of nodes impacted by this diff, the list of
    #   services impacted by this diff, then are there some files that have a global impact (meaning all nodes are
    #   potentially impacted by this diff)?
    def impacts_from(_files_diffs)
      # By default, consider all nodes of the platform are impacted by whatever diff.
      [
        [],
        [],
        true
      ]
    end

    # Get some information from this platform.
    # This information identifies the code level that is currently checked out.
    #
    # @return [Hash{Symbol => Object}] Description of this platform:
    #   - repo_name [String] The repository name
    #   - commit [Hash\\{Symbol => Object}] Information on the checked out Git commit
    #     - id [String] Commit ID
    #     - ref [String] Associated reference
    #     - message [String] Associated message
    #     - date [Time] Commit date in UTC
    #     - author [Hash\\{Symbol => Object}] Information on the author:
    #       - name [String] Name of the commit author
    #       - email [String] Email of the commit author
    #   - status [Hash\\{Symbol => Object}] Information on the checked out Git status
    #     - changed_files [Array<String>] List of changed files
    #     - added_files [Array<String>] List of added files
    #     - deleted_files [Array<String>] List of deleted files
    #     - untracked_files [Array<String>] List of untracked files
    #   - dir [String] The Git working directory
    def info
      # Keep info in a memory cache, so that we don't query git for nothing
      unless defined?(@info)
        git = nil
        begin
          git = Git.open(@repository_path)
        rescue
          log_debug "Platform #{@repository_path} is not a git repository"
        end
        @info =
          if git
            git_status = git.status_info
            git_commit = git.log(1).execute.first
            # Renames are reported as a single entry referencing the original path.
            # Report them as an added file and a deleted file, as it used to be.
            renamed_files = git_status.files.select(&:renamed?)
            {
              repo_name:
                if @name.nil?
                  # A remote now exposes a list of fetch URLs
                  git.remote_list.empty? ? File.basename(@repository_path) : File.basename(git.remote_list.first.url.first).gsub(/\.git$/, '')
                else
                  @name
                end,
              commit: {
                id: git_commit.sha,
                ref: git_commit.name,
                message: git_commit.message,
                date: git_commit.date.utc,
                author: {
                  name: git_commit.author.name,
                  email: git_commit.author.email
                }
              },
              status: {
                changed_files: git_status.changed.keys,
                added_files: git_status.added.keys + renamed_files.map(&:path),
                deleted_files: git_status.deleted.keys + renamed_files.map(&:original_path).compact,
                untracked_files: git_status.untracked.keys
              },
              dir: git.dir.to_s
            }
          else
            {
              repo_name: @name.nil? ? File.basename(@repository_path) : @name
            }
          end
      end
      @info
    end

    # Order relation
    #
    # @param other [Object] Other object to compare to
    # @return [Integer] -1, 0, or +1 depending on whether the receiver is less than, equal to, or greater than the other object
    def <=>(other)
      if other.is_a?(PlatformHandler)
        name <=> other.name
      else
        super
      end
    end
  end
end
