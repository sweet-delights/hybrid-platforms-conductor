module HybridPlatformsConductorTest
  module Helpers
    # Helpers making the tests independent of the line endings used by the local checkout.
    # A Git checkout on Windows (core.autocrlf) produces CRLF files, whereas CI checks out LF files.
    # As some parsings are line oriented, tests must always work on the same content.
    module LineEndingsHelpers
      # Rewrite all the text files of a directory using LF line endings.
      # Binary files (containing null bytes) are left untouched.
      #
      # @param dir [String] Directory to normalize
      def normalize_line_endings(dir)
        Dir.glob("#{dir}/**/*").each do |file|
          next unless File.file?(file)

          content = File.binread(file)
          next unless content.include?("\r") && !content.include?("\0")

          File.binwrite(file, content.gsub("\r\n", "\n"))
        end
      end
    end
  end
end
