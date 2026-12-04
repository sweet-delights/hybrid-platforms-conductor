module HybridPlatformsConductorTest

  module Helpers

    module CmdbHelpers

      # Get a given CMDB instance to be tested
      #
      # @param name [Symbol] The CMDB name
      # @return [Cmdb] The CMDB instance
      def cmdb(name)
        test_nodes_handler.instance_variable_get(:@cmdbs)[name]
      end

      # Register test CMDBs in the test nodes handler as the only CMDB available
      #
      # @param cmdb_names [Array<Symbol>] The test CMDBs to register
      def register_test_cmdb(cmdb_names = [:test_cmdb])
        register_plugins(
          :cmdb,
          cmdb_names.to_h do |plugin_id|
            [
              plugin_id,
              HybridPlatformsConductorTest::CmdbPlugins.const_get(plugin_id.to_s.split('_').collect(&:capitalize).join.to_sym)
            ]
          end
        )
      end

    end

  end

end
