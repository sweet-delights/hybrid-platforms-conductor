module HybridPlatformsConductor
  # Namespace for extensions of Ruby's core classes and of other gems' classes
  module CoreExtensions
    # Apply all the patches of this gem to Ruby's core classes and to other gems' classes
    def self.apply!
      SecretString::Colorize.apply!
      Symbol::Zero.apply!
      Bundler::WithoutBundledEnv.apply!
    end
  end
end
