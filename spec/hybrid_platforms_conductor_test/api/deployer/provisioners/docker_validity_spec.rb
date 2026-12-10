require 'hybrid_platforms_conductor/hpc_plugins/provisioner/docker'

# Those tests don't need any Docker engine: the dependency check is mocked.
describe HybridPlatformsConductor::HpcPlugins::Provisioner::Docker do
  context 'when checking the plugin validity' do
    before do
      # The plugin logs errors using the class loggers set by the Plugins handler
      described_class.logger = logger
      described_class.logger_stderr = logger
    end

    it 'is valid when the Docker engine is reachable' do
      expect(Docker).to receive(:ping).and_return('OK')
      expect(described_class.valid?).to be true
    end

    it 'is not valid when the Docker engine is not reachable, without raising any error' do
      expect(Docker).to receive(:ping).and_raise(
        Excon::Error::Socket,
        'No such file or directory - connect(2) for /var/run/docker.sock (Errno::ENOENT)'
      )
      expect(described_class.valid?).to be false
    end
  end
end
