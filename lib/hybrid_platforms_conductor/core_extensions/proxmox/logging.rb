require 'proxmox'

module HybridPlatformsConductor
  module CoreExtensions
    # Namespace for extensions of the Proxmox gem
    module Proxmox
      # Extensions for the Proxmox gem's main class, that log the API responses and allow re-authentications
      module Logging
        include HybridPlatformsConductor::LoggerHelpers

        # @return [Logger] The logger used for debug and info logs
        attr_accessor :logger

        # @return [Logger] The logger used for warnings and errors
        attr_accessor :logger_stderr

        # Check the response received from the Proxmox API, log it, then delegate to the original implementation.
        #
        # @param response [RestClient::Response] The HTTP response received from the Proxmox API
        # @return [Object, String] The response's data if the API call succeeded, or a String describing the error
        def check_response(response)
          msg = "Response from Proxmox API: #{response} - #{response.net_http_res.message}"
          log_debug msg
          log_warn msg if response.code >= 400 && !log_debug?
          super
        end

        # Re-authenticate the Proxmox instance
        # This can be useful when the API returns errors due to invalidated tokens
        def reauthenticate
          log_debug 'Force re-authentication to Proxmox'
          @auth_params = create_ticket
        end

        # Apply this patch to the Proxmox client class
        #
        # @return [void]
        def self.apply!
          ::Proxmox::Proxmox.prepend(self)
        end
      end
    end
  end
end
