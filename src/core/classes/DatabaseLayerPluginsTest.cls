@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DatabaseLayerPluginsTest {
	/** @description Counts reads of CountingRequest.readCount, which JSON.serialize makes **/
	private static Integer numRequestReads = 0;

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
	private static void shouldLogDmlOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);
		Lead record = DatabaseLayerPluginsTest.mockLead();

		Test.startTest();
		DatabaseLayer.Dml.doUpdate(record);
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('DML: Processed UPDATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isFalse(hasResults, 'Wrote attached results into the message');
		Assert.areEqual(new List<SObject>{ record }, entry?.get('recordList'), 'Wrong records');
		Assert.isInstanceOfType(entry?.get('databaseResultList'), List<Database.SaveResult>.class, 'Wrong results');
		Assert.isInstanceOfType(entry?.get('tags'), List<String>.class, 'Older Nebula versions need a List<String>');
		Assert.areEqual(new List<String>{ 'apex-database-layer' }, entry?.get('tags'), 'Wrong tags');
	}

	@IsTest
	private static void shouldWriteResultsIntoTheMessageForOlderNebulaVersions() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(false);
		Lead record = DatabaseLayerPluginsTest.mockLead();

		Test.startTest();
		DatabaseLayer.Dml.doUpdate(record);
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Boolean hasAttachedResults = entry?.containsKey('databaseResultList');
		Assert.isFalse(hasAttachedResults, 'Attached results Nebula cannot read');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
	}

	@IsTest
	private static void shouldIgnoreFrameworkOriginsInNebula() {
		Test.startTest();
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);
		Test.stopTest();

		for (System.Type origin : new List<System.Type>{ Dml.class, Soql.class, DatabaseLayerPlugins.class }) {
			Boolean isIgnored = nebula.ignoredOrigins?.contains(origin);
			Assert.isTrue(isIgnored, 'Did not ignore ' + origin);
		}
	}

	@IsTest
	private static void shouldLogFailedDmlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerPluginsTest.failUpdate();
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('ERROR', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('DML: Error processing UPDATE');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.isInstanceOfType(entry?.get('exception'), System.DmlException.class, 'Did not attach the error');
	}

	@IsTest
	private static void shouldLogSoqlRecordsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);
		Lead record = DatabaseLayerPluginsTest.mockLead();
		MockSoql.setGlobalMock()?.withResults(new List<Lead>{ record });

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
		Test.stopTest();

		Assert.areEqual(2, nebula.entries?.size(), 'Wrong # of entries');
		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('FINEST', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('SOQL: Processed QUERY');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.areEqual(new List<SObject>{ record }, entry?.get('recordList'), 'Wrong records');
	}

	@IsTest
	private static void shouldWriteOtherSoqlResultsIntoTheNebulaMessage() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.countQuery();
		Test.stopTest();

		Integer lastIndex = nebula.entries?.size() - 1;
		Map<String, Object> entry = nebula.entries?.get(lastIndex);
		String message = (String) entry?.get('message');
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results into the message: ' + message);
		Boolean hasAttachedRecords = entry?.containsKey('recordList');
		Assert.isFalse(hasAttachedRecords, 'Attached a count as records');
	}

	@IsTest
	private static void shouldLogFailedSoqlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);
		MockSoql.setGlobalMock()?.withError();

		Test.startTest();
		try {
			DatabaseLayer.Soql.newQuery(Lead.SObjectType)?.query();
			Assert.fail('A System.QueryException was not thrown');
		} catch (System.QueryException expected) {
			// As expected...
		}
		Test.stopTest();

		Map<String, Object> entry = nebula.entries?.get(1);
		String message = (String) entry?.get('message');
		Assert.areEqual('ERROR', entry?.get('loggingLevel'), 'Wrong level');
		Boolean isExpectedEntry = message?.startsWith('SOQL: Error processing QUERY');
		Assert.isTrue(isExpectedEntry, 'Wrong message: ' + message);
		Assert.isInstanceOfType(entry?.get('exception'), System.QueryException.class, 'Did not attach the error');
	}

	@IsTest
	private static void shouldLogAtConfiguredLevels() {
		DatabaseLayerPluginsTest.mockLogLevels('debug', 'WARN');
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerPluginsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('DEBUG', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('WARN', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldSkipEntriesAtLevelNone() {
		DatabaseLayerPluginsTest.mockLogLevels('NONE', 'ERROR');
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerPluginsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual(1, nebula.entries?.size(), 'Did not skip the NONE entries');
		Assert.areEqual('ERROR', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong entry');
	}

	@IsTest
	private static void shouldSerializeRequestsIntoTheMessage() {
		DatabaseLayerPlugins.DebugLogger logger = new DatabaseLayerPlugins.DebugLogger();
		CountingRequest request = new CountingRequest();

		Test.startTest();
		logger.processPreDml(request);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerPluginsTest.numRequestReads, 'Did not serialize the request');
	}

	@IsTest
	private static void shouldSkipSerializingRequestsAtLevelNone() {
		DatabaseLayerPluginsTest.mockLogLevels('NONE', 'NONE');
		DatabaseLayerPlugins.DebugLogger logger = new DatabaseLayerPlugins.DebugLogger();
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processPostDml(request, null);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerPluginsTest.numRequestReads, 'Serialized a request at level NONE');
	}

	@IsTest
	private static void shouldLogAtDefaultLevelsWhenConfiguredLevelsAreInvalid() {
		DatabaseLayerPluginsTest.mockLogLevels('bogus', 'bogus');
		FakeCallableLogger nebula = DatabaseLayerPluginsTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerPluginsTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('FINEST', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('ERROR', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldDoNothingWithoutNebula() {
		DatabaseLayerPlugins.NebulaLogger logger = new DatabaseLayerPlugins.NebulaLogger();
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerPluginsTest.numRequestReads, 'Built entries without Nebula');
	}

	@IsTest
	private static void shouldWriteRecordsAndResultsIntoTheDebugMessage() {
		List<String> lines = new List<String>{ 'DML: Processed UPDATE' };
		Lead record = DatabaseLayerPluginsTest.mockLead();
		List<SObject> records = new List<SObject>{ record };
		List<Object> results = new List<Object>{ 'result' };

		Test.startTest();
		String message = new DatabaseLayerPlugins.DebugLogger().formatMessage(lines, records, results);
		Test.stopTest();

		Boolean hasRecords = message?.contains('Records:');
		Assert.isTrue(hasRecords, 'Did not write records: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results: ' + message);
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
		String loggerName = DatabaseLayerPlugins.DebugLogger.class.getName();

		Test.startTest();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(loggerName);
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
	 * @description Runs an update that MockDml fails, and catches its DmlException
	 */
	private static void failUpdate() {
		Lead record = DatabaseLayerPluginsTest.mockLead();
		MockDml.shouldFail();
		try {
			DatabaseLayer.Dml.doUpdate(record);
			Assert.fail('A System.DmlException was not thrown');
		} catch (System.DmlException expected) {
			// As expected...
		}
	}

	/**
	 * @description Builds a mock lead with an Id
	 * @return The lead
	 */
	private static Lead mockLead() {
		return (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
	}

	/**
	 * @description Mocks the LoggerPreAndPostLevel and LoggerErrorLevel parameters
	 * @param preAndPostLevel The LoggerPreAndPostLevel value
	 * @param errorLevel The LoggerErrorLevel value
	 */
	private static void mockLogLevels(String preAndPostLevel, String errorLevel) {
		DatabaseLayerParameter__mdt preAndPostParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'LoggerPreAndPostLevel',
			Value__c = preAndPostLevel
		);
		DatabaseLayerParameter__mdt errorParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'LoggerErrorLevel',
			Value__c = errorLevel
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(preAndPostParam)?.add(errorParam);
	}

	/**
	 * @description Registers a NebulaLogger as both plugins, with a fake CallableLogger in place of Nebula
	 * @param hasIgnoreOrigin Whether the fake has the ignoreOrigin action and databaseResultList argument
	 * @return The fake, which records each call
	 */
	private static FakeCallableLogger useFakeNebula(Boolean hasIgnoreOrigin) {
		FakeCallableLogger nebula = new FakeCallableLogger(hasIgnoreOrigin);
		DatabaseLayer.useMocks();
		DatabaseLayerPlugins.NebulaLogger logger = new DatabaseLayerPlugins.NebulaLogger(nebula);
		DatabaseLayer.Plugins.Dml = logger;
		DatabaseLayer.Plugins.Soql = logger;
		return nebula;
	}

	/**
	 * @description A logger that queries while it loads. Reading the real parameters does the same, and both queries
	 * go through the plugins that are still loading.
	 */
	public class QueryingLogger extends DatabaseLayerPlugins.DebugLogger {
		/**
		 * @description Runs a query through DatabaseLayer.Soql
		 */
		public QueryingLogger() {
			super();
			DatabaseLayer.Soql.newQuery(User.SObjectType)?.query();
		}
	}

	/**
	 * @description A DML request that counts each time JSON.serialize reads it
	 */
	private class CountingRequest extends Dml.Request {
		/** @description Counts each read in DatabaseLayerPluginsTest.numRequestReads **/
		public Integer readCount {
			get {
				DatabaseLayerPluginsTest.numRequestReads++;
				return DatabaseLayerPluginsTest.numRequestReads;
			}
		}

		/**
		 * @description Creates an update request with no records
		 */
		private CountingRequest() {
			super(Dml.Operation.DO_UPDATE, new List<SObject>{});
		}
	}

	/**
	 * @description Stands in for Nebula Logger's CallableLogger, which CI orgs don't have installed
	 */
	private class FakeCallableLogger implements System.Callable {
		/** @description Arguments of each newEntry call **/
		public final List<Map<String, Object>> entries;
		/** @description Types passed to each ignoreOrigin call **/
		public final List<System.Type> ignoredOrigins;
		/** @description Whether this Nebula version has the ignoreOrigin action and databaseResultList argument **/
		private final Boolean hasIgnoreOrigin;

		/**
		 * @description Creates a fake for a Nebula version with or without the ignoreOrigin action
		 * @param hasIgnoreOrigin Whether this Nebula version has the ignoreOrigin action
		 */
		private FakeCallableLogger(Boolean hasIgnoreOrigin) {
			this.entries = new List<Map<String, Object>>{};
			this.ignoredOrigins = new List<System.Type>{};
			this.hasIgnoreOrigin = hasIgnoreOrigin;
		}

		/**
		 * @description Records each call. Like CallableLogger, reports an unknown action as a failure instead of throwing
		 * @param action The CallableLogger action, ex: newEntry
		 * @param arguments The action's named arguments
		 * @return The output map, with isSuccess
		 */
		public Object call(String action, Map<String, Object> arguments) {
			Boolean isNewEntry = action == 'newEntry';
			Boolean isSuccess = isNewEntry || this.hasIgnoreOrigin;
			if (isNewEntry) {
				this.entries?.add(arguments);
			} else if (isSuccess) {
				System.Type origin = (System.Type) arguments?.get('apexType');
				this.ignoredOrigins?.add(origin);
			}
			return new Map<String, Object>{ 'isSuccess' => isSuccess };
		}
	}
}
