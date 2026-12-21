@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DatabaseLayerPluginsTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldInitPluginObjectFromCustomMetadata() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = DatabaseLayerTestUtils.SamplePlugin.class.getName()
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Dml.PreAndPostProcessor example = (Dml.PreAndPostProcessor) DatabaseLayer.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNotNull(example, 'Did not generate an object from CMDT');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginNotConstructable() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = 'Soql' // No public 0-arg constructor
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfPluginInvalid() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = 'not a real object name'
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingPluginName() {
		String parameterName = 'DmlPreAndPostProcessor';
		DatabaseLayerParameter__mdt mockParam = new DatabaseLayerParameter__mdt(
			DeveloperName = parameterName,
			Value__c = null
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(mockParam);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins.initPlugin(parameterName);
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldReturnNullPluginIfMissingSettingsRecords() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);

		Test.startTest();
		Object plugin = DatabaseLayer.Plugins.initPlugin('DmlPreAndPostProcessor');
		Test.stopTest();

		Assert.isNull(plugin, 'Did not return null plugin');
	}

	@IsTest
	private static void shouldLoadPluginsWhenTheFrameworkStarts() {
		// Mock before anything touches DatabaseLayer, so its static initializer reads the mock:
		String pluginName = DatabaseLayerPluginsTest.QueryingLogger.class.getName();
		DatabaseLayerParameter__mdt param = new DatabaseLayerParameter__mdt(
			DeveloperName = 'DmlPreAndPostProcessor',
			Value__c = pluginName
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(param);

		Test.startTest();
		Dml.PreAndPostProcessor plugin = DatabaseLayer.Plugins.Dml;
		Test.stopTest();

		Assert.isInstanceOfType(plugin, DatabaseLayerPluginsTest.QueryingLogger.class, 'Did not load the plugin');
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
	private static void shouldSkipPluginsOfTheWrongType() {
		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('Account');
		Test.stopTest();

		Assert.isNull(DatabaseLayer.Plugins.Dml, 'Loaded a DML plugin of the wrong type');
		Assert.isNull(DatabaseLayer.Plugins.Soql, 'Loaded a SOQL plugin of the wrong type');
	}

	// **** HELPER **** //
	/**
	 * @description A logger that queries while it loads. Reading the real parameters does the same, and both queries
	 * go through the plugins that are still loading.
	 */
	public class QueryingLogger extends DatabaseLayerLogger {
		/** @description The last entry written, or null **/
		public DatabaseLayerLogger.LogEntry lastEntry;

		/**
		 * @description Runs a query through DatabaseLayer.Soql
		 */
		public QueryingLogger() {
			DatabaseLayer.Soql.newQuery(User.SObjectType)?.query();
		}

		/**
		 * @description Keeps the entry instead of writing it, since this logger only tests loading
		 * @param entry The entry to write
		 */
		protected override void writeEntry(DatabaseLayerLogger.LogEntry entry) {
			this.lastEntry = entry;
		}
	}
}
