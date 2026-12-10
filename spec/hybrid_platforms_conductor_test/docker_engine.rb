module HybridPlatformsConductorTest
  # Know if a Docker engine is reachable from this environment.
  # This is used to skip Docker integration tests when no engine is available (for example when Docker Desktop's WSL
  # integration is not enabled, or when the Docker daemon is not running).
  module DockerEngine
    class << self
      # Is a Docker engine reachable from this environment?
      # Keep the result in a cache, as querying the Docker engine can be slow.
      #
      # @return [Boolean] Is a Docker engine reachable?
      def available?
        check_engine unless defined?(@available)
        @available
      end

      # Get the reason why the Docker engine is not reachable, useful to help debugging.
      #
      # @return [String, nil] The reason why the Docker engine is not reachable, or nil if it is reachable
      def unavailable_reason
        check_engine unless defined?(@available)
        @unavailable_reason
      end

      private

      # Check the Docker engine availability, and keep the result in a cache.
      # The Docker API is only required here, so that this file can be loaded from the specs configuration.
      def check_engine
        @available =
          begin
            require 'docker-api'
            ::Docker.validate_version!
            true
          rescue LoadError, StandardError => e
            @unavailable_reason = e.message
            false
          end
      end
    end
  end
end
