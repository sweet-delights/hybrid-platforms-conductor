require 'net/ssh'
require 'hybrid_platforms_conductor/hpc_plugins/provisioner/docker'

describe HybridPlatformsConductor::HpcPlugins::Provisioner::Docker do

  # Setup a test platform with a test Docker image
  #
  # Parameters::
  # * *environment* (String): Environment to use [default = 'test']
  # * Proc: Code called when everything is setup
  #   * Parameters::
  #     * *docker_instance* (Provisioner): A new Provisioner instance targeting the Docker container
  #     * *repository* (String): The platforms' repository
  def with_test_docker_platform(environment = 'test')
    with_repository('platform') do |repository|
      docker_image_path = "#{repository}/docker_image"
      FileUtils.mkdir_p docker_image_path
      FileUtils.cp "#{__dir__}/docker/Dockerfile", "#{docker_image_path}/Dockerfile"
      with_platforms("
        os_image :test_image, '#{docker_image_path}'
        test_platform path: '#{repository}'
      ") do
        register_platform_handlers test: HybridPlatformsConductorTest::PlatformHandlerPlugins::Test
        self.test_platforms_info = { 'platform' => {
          nodes: { 'node' => { meta: { host_ip: '192.168.42.42', image: 'test_image' } } }
        } }
        instance = HybridPlatformsConductor::HpcPlugins::Provisioner::Docker.new(
          'node',
          environment: environment,
          logger: logger,
          logger_stderr: logger,
          config: test_config,
          cmd_runner: test_cmd_runner,
          nodes_handler: test_nodes_handler,
          actions_executor: test_actions_executor
        )
        yield instance, repository
      end
    end
  end

  it 'creates an instance' do
    # Make sure we use a unique environment for this test
    environment = "test_#{Process.pid}_#{(Time.now - Process.clock_gettime(Process::CLOCK_BOOTTIME)).strftime('%Y%m%d%H%M%S')}"
    with_test_docker_platform(environment) do |instance|
      expect(Docker::Container).to receive(:create).and_call_original
      instance.create
      instance.wait_for_state! :created
      begin
        # Test that the instance is created
        expect(Docker::Container.all(all: true).find { |container| container.info['Names'].include? "/hpc_docker_container_node_#{environment}" }).not_to be_nil
        expect(instance.state).to eq :created
      ensure
        # Clean the Docker containers if needed
        instance.destroy unless instance.state == :missing
      end
    end
  end

  it 'reuses an instance already created' do
    with_test_docker_platform do |instance|
      instance.create
      instance.wait_for_state! :created
      begin
        expect(Docker::Container).not_to receive(:create)
        instance.create
        expect(instance.state).to eq :created
      ensure
        # Clean the Docker containers if needed
        instance.destroy unless instance.state == :missing
      end
    end
  end

  it 'starts an instance' do
    with_test_docker_platform("test_#{Process.pid}_#{(Time.now - Process.clock_gettime(Process::CLOCK_BOOTTIME)).strftime('%Y%m%d%H%M%S')}") do |instance|
      instance.create
      begin
        instance.start
        instance.wait_for_state! :running
        instance.wait_for_port! 22
        # Test that the instance is running correctly
        # The SSH server can be reachable at the TCP level while still being unable to serve SSH: the container might
        # still be booting (PAM then rejects connections with "System is booting up. See pam_nologin(8)"), or sshd might
        # reset the connection (Errno::ECONNRESET) while initializing.
        # As net-ssh does not retry a rejected password (it prompts for one instead, which raises Errno::ENOTTY when
        # there is no TTY to prompt on, as in CI), we retry the whole check, as long as the instance is running.
        message = nil
        timeout = 60
        start_time = Time.now
        begin
          Net::SSH.start(
            instance.ip,
            'root',
            password: 'root_pwd',
            auth_methods: ['password'],
            verify_host_key: :never,
            non_interactive: true,
            # Don't let a hanging attempt eat the whole retry budget
            timeout: 10
          ) do |ssh|
            message = ssh.exec!('echo UpAndRunning')
          end
        rescue Net::SSH::Exception, SystemCallError, IOError, SocketError => e
          # Any of those errors can happen while the instance's SSH server is still initializing
          raise "[ #{instance.ip} ] - Instance is in state #{instance.state} while waiting for SSH to be ready (#{e.class}: #{e.message})" if instance.state != :running
          raise if Time.now - start_time > timeout

          instance.log_warn "SSH is not ready yet on #{instance.ip}:22 (#{e.class}: #{e.message}), retrying in 1s..."
          sleep 1
          retry
        end
        expect(message).to eq "UpAndRunning\n"
        expect(instance.state).to eq :running
      ensure
        # Clean the Docker containers if needed
        instance.stop if instance.state == :running
        instance.destroy unless instance.state == :missing
      end
    end
  end

  it 'stops an instance' do
    # Make sure we use a unique environment for this test
    with_test_docker_platform("test_#{Process.pid}_#{(Time.now - Process.clock_gettime(Process::CLOCK_BOOTTIME)).strftime('%Y%m%d%H%M%S')}") do |instance|
      instance.create
      begin
        instance.start
        instance.wait_for_state! :running
        instance.stop
        expect(instance.state).to eq :exited
      ensure
        # Clean the Docker containers if needed
        instance.destroy unless instance.state == :missing
      end
    end
  end

  it 'destroys an instance' do
    # Make sure we use a unique environment for this test
    with_test_docker_platform("test_#{Process.pid}_#{(Time.now - Process.clock_gettime(Process::CLOCK_BOOTTIME)).strftime('%Y%m%d%H%M%S')}") do |instance|
      instance.create
      instance.wait_for_state! :created
      instance.destroy
      expect(instance.state).to eq :missing
    end
  end

end
