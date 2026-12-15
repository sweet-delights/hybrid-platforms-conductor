require 'colorize'
require 'secret_string'

module HybridPlatformsConductor
  module CoreExtensions
    # Namespace for extensions of the SecretString class
    module SecretString
      # Add colorization methods to SecretString, but always directed to the silenced string as we NEVER want to modify/clone a secret.
      module Colorize
        # Apply this patch to SecretString
        #
        # @return [void]
        def self.apply!
          ::SecretString.class_eval do
            extend ::Colorize::ClassMethods

            def_delegators :@silenced_str, *%i[
              colorize
              uncolorize
              colorized?
            ]

            color_methods
            modes_methods
          end
        end
      end
    end
  end
end
