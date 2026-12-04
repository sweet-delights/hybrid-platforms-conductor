# Shared examples for repositories whose head commit is on a branch accepted for production deployments.
# The accepted branch name is passed as a block parameter.
shared_examples 'a production branch' do |branch|
  it "allows deployment if branch is on #{branch}" do
    with_test_platform_for_services_test(initial_branch: branch) do
      expect(test_services_handler.barrier_to_deploy(services: { 'node1' => %w[service1] }, local_environment: false)).to be_nil
    end
  end

  it "allows deployment if branch is on a #{branch} remote" do
    with_test_platform_for_services_test(initial_branch: branch) do |repository|
      # Use a different repository as the remote, so that only the remote tracking branch matches the head commit
      with_repository("#{File.basename(repository)}_remote", as_git: true, initial_branch: branch) do |remote_repo|
        git = Git.open(repository)
        git.remote_add('another_remote', remote_repo)
        git.fetch('another_remote')
        git.checkout("remotes/another_remote/#{branch}")
        expect(test_services_handler.barrier_to_deploy(services: { 'node1' => %w[service1] }, local_environment: false)).to be_nil
      end
    end
  end

  it "allows deployment if branch is on #{branch} even if not checked-out" do
    with_test_platform_for_services_test(initial_branch: branch) do |repository|
      Git.open(repository).checkout('other_branch', new_branch: true)
      expect(test_services_handler.barrier_to_deploy(services: { 'node1' => %w[service1] }, local_environment: false)).to be_nil
    end
  end
end

describe HybridPlatformsConductor::ServicesHandler do
  context 'when checking deployment authorization' do
    # Setup a test platform for our services testing
    #
    # @param initial_branch [String] Name of the initial Git branch
    # @yield [repository] Code called when platform is setup
    # @yieldparam repository [String] Platform repository path
    def with_test_platform_for_services_test(initial_branch: 'master', &)
      with_test_platform(
        {
          nodes: { 'node1' => { services: %w[service1] }, 'node2' => {}, 'node3' => {} },
          deployable_services: %w[service1]
        },
        as_git: true,
        initial_branch: initial_branch,
        &
      )
    end

    # Create a commit on a new branch and check it out
    #
    # @param repository [String] Path to the git repository
    # @param branch [String] Name of the branch to create
    def checkout_new_branch_with_commit_on(repository, branch)
      git = Git.open(repository)
      git.checkout(branch, new_branch: true)
      FileUtils.touch("#{repository}/#{branch}_file")
      git.add("#{branch}_file")
      git.commit("Test commit on #{branch}")
    end

    it 'allows deployment in local environment' do
      with_test_platform_for_services_test do
        with_cmd_runner_mocked([]) do
          expect(test_services_handler.barrier_to_deploy(services: { 'node1' => %w[service1] }, local_environment: true)).to be_nil
        end
      end
    end

    it 'allows deployment if it is not a git repository' do
      with_test_platform(
        {
          nodes: { 'node1' => { services: %w[service1] }, 'node2' => {}, 'node3' => {} },
          deployable_services: %w[service1]
        }
      ) do
        expect(test_services_handler.barrier_to_deploy(services: { 'node1' => %w[service1] }, local_environment: false)).to be_nil
      end
    end

    # Both master and main are accepted as production branches
    %w[master main].each do |branch|
      it_behaves_like 'a production branch', branch
    end

    it 'refuses deployment if branch is not master nor main' do
      with_test_platform_for_services_test do |repository|
        checkout_new_branch_with_commit_on(repository, 'other_branch')
        expect(
          test_services_handler.barrier_to_deploy(
            services: { 'node1' => %w[service1] },
            local_environment: false
          )
        ).to eq "The following platforms have not checked out master nor main: #{repository}. " \
                'Only master or main should be deployed in production.'
      end
    end

    it 'checks for master or main branch on all platforms before allowing deployment' do
      with_test_platforms(
        {
          'platform1' => { nodes: { 'node1' => { services: %w[service1] } }, deployable_services: %w[service1] },
          'platform2' => { nodes: { 'node2' => { services: %w[service2] } }, deployable_services: %w[service2] },
          'platform3' => { nodes: { 'node3' => { services: %w[service3] } }, deployable_services: %w[service3] }
        },
        as_git: true
      ) do |repositories|
        # Make platform2 be on main only, while the others stay on master
        checkout_new_branch_with_commit_on(repositories['platform2'], 'main')
        expect(
          test_services_handler.barrier_to_deploy(
            services: { 'node1' => %w[service1], 'node2' => %w[service2], 'node3' => %w[service3] },
            local_environment: false
          )
        ).to be_nil
      end
    end

    it 'refuses deployment if at least 1 platform is not on master nor main' do
      with_test_platforms(
        {
          'platform1' => { nodes: { 'node1' => { services: %w[service1] } }, deployable_services: %w[service1] },
          'platform2' => { nodes: { 'node2' => { services: %w[service2] } }, deployable_services: %w[service2] },
          'platform3' => { nodes: { 'node3' => { services: %w[service3] } }, deployable_services: %w[service3] },
          'platform4' => { nodes: { 'node4' => { services: %w[service4] } }, deployable_services: %w[service4] }
        },
        as_git: true
      ) do |repositories|
        checkout_new_branch_with_commit_on(repositories['platform2'], 'other_branch')
        checkout_new_branch_with_commit_on(repositories['platform4'], 'other_branch')
        expect(
          test_services_handler.barrier_to_deploy(
            services: { 'node1' => %w[service1], 'node2' => %w[service2], 'node3' => %w[service3], 'node4' => %w[service4] },
            local_environment: false
          )
        ).to eq "The following platforms have not checked out master nor main: #{repositories['platform2']}, " \
                "#{repositories['platform4']}. Only master or main should be deployed in production."
      end
    end

    it 'ignores platforms not having to be packaged to check for deployment authorization' do
      with_test_platforms(
        {
          'platform1' => { nodes: { 'node1' => { services: %w[service1] } }, deployable_services: %w[service1] },
          'platform2' => { nodes: { 'node2' => { services: %w[service2] } }, deployable_services: %w[service2] },
          'platform3' => { nodes: { 'node3' => { services: %w[service3] } }, deployable_services: %w[service3] },
          'platform4' => { nodes: { 'node4' => { services: %w[service4] } }, deployable_services: %w[service4] }
        },
        as_git: true
      ) do |repositories|
        checkout_new_branch_with_commit_on(repositories['platform2'], 'other_branch')
        checkout_new_branch_with_commit_on(repositories['platform4'], 'other_branch')
        expect(
          test_services_handler.barrier_to_deploy(
            services: { 'node1' => %w[service1 service3] },
            local_environment: false
          )
        ).to be_nil
      end
    end
  end
end
