module HybridPlatformsConductor
  module CoreExtensions
    # Namespace for extensions of Ruby's Symbol class
    module Symbol
      # Allow status codes represented by symbols to be tested with zero?
      module Zero
        # Does the symbol equal zero?
        #
        # @return [false] It does not.
        def zero?
          false
        end

        # Apply this patch to Symbol, as status codes are represented by symbols in case of errors
        #
        # @return [void]
        def self.apply!
          ::Symbol.include(self)
        end
      end
    end
  end
end
