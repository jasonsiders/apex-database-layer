@IsTest
private class DatabaseLayerPluginsTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldInitPluginObjectFromCustomMetadata() {
		String parameterName = 'DmlPreAndPostProcessor';
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.mockParameter(parameterName, pluginName);

		Test.startTest();
		Dml.PreAndPostProcessor plugin = (Dml.PreAndPostProcessor) DatabaseLayer.Plugins?.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNotNull(plugin, 'Did not generate an object from CMDT');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginNotConstructable() {
		String parameterName = 'DmlPreAndPostProcessor';
		// No public 0-arg constructor:
		DatabaseLayerTestUtils.mockParameter(parameterName, 'Soql');

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins?.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginInvalid() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerTestUtils.mockParameter(parameterName, 'not a real object name');

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins?.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingPluginName() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerTestUtils.mockParameter(parameterName, null);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins?.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingSettingsRecords() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins?.initPlugin('DmlPreAndPostProcessor');
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldLoadPluginsWhenTheFrameworkStarts() {
		// Mock before anything touches DatabaseLayer, so its static initializer reads the mock:
		String pluginName = DatabaseLayerPluginsTest.QueryingPlugin.class.getName();
		DatabaseLayerTestUtils.mockParameter('DmlPreAndPostProcessor', pluginName);

		Test.startTest();
		Dml.PreAndPostProcessor plugin = DatabaseLayer.Plugins.Dml;
		Test.stopTest();

		Assert.isInstanceOfType(plugin, DatabaseLayerPluginsTest.QueryingPlugin.class, 'Did not load the plugin');
	}

	@IsTest
	private static void shouldShareOnePluginWhenBothParametersNameTheSameClass() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();

		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		Test.stopTest();

		Object dmlPlugin = DatabaseLayer.Plugins.Dml;
		Object soqlPlugin = DatabaseLayer.Plugins.Soql;
		Assert.isNotNull(dmlPlugin, 'Did not load the plugin');
		Assert.isTrue(dmlPlugin === soqlPlugin, 'Loaded a separate instance for each parameter');
	}

	@IsTest
	private static void shouldShareOnePluginWhenClassNamesDifferInCase() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.mockParameter('DmlPreAndPostProcessor', pluginName);
		String lowercaseName = pluginName?.toLowerCase();

		Test.startTest();
		DatabaseLayerTestUtils.initEmailPlugin(lowercaseName);
		Test.stopTest();

		Object dmlPlugin = DatabaseLayer.Plugins.Dml;
		Object emailPlugin = DatabaseLayer.Plugins.Emails;
		Assert.isNotNull(emailPlugin, 'Did not load the plugin');
		Assert.isTrue(dmlPlugin === emailPlugin, 'Loaded a separate instance for each case');
	}

	@IsTest
	private static void shouldShareOnePluginWithTheEmailParameter() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.mockParameter('DmlPreAndPostProcessor', pluginName);

		Test.startTest();
		DatabaseLayerTestUtils.initEmailPlugin(pluginName);
		Test.stopTest();

		Object dmlPlugin = DatabaseLayer.Plugins.Dml;
		Object emailPlugin = DatabaseLayer.Plugins.Emails;
		Assert.isNotNull(emailPlugin, 'Did not load the plugin');
		Assert.isTrue(dmlPlugin === emailPlugin, 'Loaded a separate instance for each parameter');
	}

	@IsTest
	private static void shouldSkipPluginsOfTheWrongType() {
		DatabaseLayerTestUtils.mockParameter('EmailPreAndPostProcessor', 'Account');

		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('Account');
		Test.stopTest();

		Assert.isNull(DatabaseLayer.Plugins.Dml, 'Loaded a DML plugin of the wrong type');
		Assert.isNull(DatabaseLayer.Plugins.Emails, 'Loaded an email plugin of the wrong type');
		Assert.isNull(DatabaseLayer.Plugins.Soql, 'Loaded a SOQL plugin of the wrong type');
	}

	// **** HELPER **** //
	/**
	 * @description A plugin that queries while it loads, as reading the real parameters does
	 * Both queries go through the plugins that are still loading
	 */
	public class QueryingPlugin extends DatabaseLayerTestUtils.SamplePlugin {
		/** @description Runs a query through DatabaseLayer.Soql */
		public QueryingPlugin() {
			DatabaseLayer.Soql?.newQuery(User.SObjectType)?.query();
		}
	}
}
