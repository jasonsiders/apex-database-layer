@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class DatabaseLayerLoggerTest {
	/** @description Counts reads of CountingRequest.readCount, which JSON.serialize makes **/
	private static Integer numRequestReads = 0;

	// **** TESTS **** //
	@IsTest
	private static void shouldLogDmlOperationsToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Lead record = DatabaseLayerLoggerTest.mockLead();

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
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(false);
		Lead record = DatabaseLayerLoggerTest.mockLead();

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
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Test.stopTest();

		for (System.Type origin : new List<System.Type>{ Dml.class, Soql.class, DatabaseLayerLogger.class }) {
			Boolean isIgnored = nebula.ignoredOrigins?.contains(origin);
			Assert.isTrue(isIgnored, 'Did not ignore ' + origin);
		}
	}

	@IsTest
	private static void shouldLogFailedDmlToNebula() {
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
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
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
		Lead record = DatabaseLayerLoggerTest.mockLead();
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
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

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
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);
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
		DatabaseLayerLoggerTest.mockLogLevels('debug', 'WARN');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('DEBUG', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('WARN', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldSkipEntriesAtLevelNone() {
		DatabaseLayerLoggerTest.mockLogLevels('NONE', 'ERROR');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual(1, nebula.entries?.size(), 'Did not skip the NONE entries');
		Assert.areEqual('ERROR', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong entry');
	}

	@IsTest
	private static void shouldSerializeRequestsIntoTheMessage() {
		DatabaseLayerLogger.DebugOnly logger = new DatabaseLayerLogger.DebugOnly();
		CountingRequest request = new CountingRequest();

		Test.startTest();
		logger.processPreDml(request);
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerLoggerTest.numRequestReads, 'Did not serialize the request');
	}

	@IsTest
	private static void shouldSkipSerializingRequestsAtLevelNone() {
		DatabaseLayerLoggerTest.mockLogLevels('NONE', 'NONE');
		DatabaseLayerLogger.DebugOnly logger = new DatabaseLayerLogger.DebugOnly();
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processPostDml(request, null);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerLoggerTest.numRequestReads, 'Serialized a request at level NONE');
	}

	@IsTest
	private static void shouldLogAtDefaultLevelsWhenConfiguredLevelsAreInvalid() {
		DatabaseLayerLoggerTest.mockLogLevels('bogus', 'bogus');
		FakeCallableLogger nebula = DatabaseLayerLoggerTest.useFakeNebula(true);

		Test.startTest();
		DatabaseLayerLoggerTest.failUpdate();
		Test.stopTest();

		Assert.areEqual('FINEST', nebula.entries?.get(0)?.get('loggingLevel'), 'Wrong pre and post level');
		Assert.areEqual('ERROR', nebula.entries?.get(1)?.get('loggingLevel'), 'Wrong error level');
	}

	@IsTest
	private static void shouldLoadThroughTheirParameters() {
		DatabaseLayerParameter__mdt dmlParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'DmlPreAndPostProcessor',
			Value__c = DatabaseLayerLogger.DebugOnly.class.getName()
		);
		DatabaseLayerParameter__mdt soqlParam = new DatabaseLayerParameter__mdt(
			DeveloperName = 'SoqlPreAndPostProcessor',
			Value__c = DatabaseLayerLogger.Nebula.class.getName()
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(dmlParam)?.add(soqlParam);

		Test.startTest();
		DatabaseLayer.Plugins.init();
		Test.stopTest();

		// Type.newInstance only calls a public no-arg constructor
		Assert.isInstanceOfType(
			DatabaseLayer.Plugins.Dml,
			DatabaseLayerLogger.DebugOnly.class,
			'Did not load DebugOnly'
		);
		Assert.isInstanceOfType(DatabaseLayer.Plugins.Soql, DatabaseLayerLogger.Nebula.class, 'Did not load Nebula');
	}

	@IsTest
	private static void shouldDoNothingWithoutNebula() {
		DatabaseLayerLogger.Nebula logger = new DatabaseLayerLogger.Nebula(null);
		CountingRequest request = new CountingRequest();
		System.DmlException error = new System.DmlException();

		Test.startTest();
		logger.processPreDml(request);
		logger.processDmlError(request, error);
		Test.stopTest();

		Assert.areEqual(0, DatabaseLayerLoggerTest.numRequestReads, 'Built entries without Nebula');
	}

	@IsTest
	private static void shouldWriteRecordsAndResultsIntoTheDebugMessage() {
		List<String> lines = new List<String>{ 'DML: Processed UPDATE' };
		DatabaseLayerLogger.LogEntry entry = new DatabaseLayerLogger.LogEntry(System.LoggingLevel.FINEST, lines);
		Lead record = DatabaseLayerLoggerTest.mockLead();
		entry.records = new List<SObject>{ record };
		entry.databaseResults = new List<Object>{ 'result' };

		Test.startTest();
		String message = new DatabaseLayerLogger.DebugOnly().formatMessage(entry);
		Test.stopTest();

		Boolean hasRecords = message?.contains('Records:');
		Assert.isTrue(hasRecords, 'Did not write records: ' + message);
		Boolean hasResults = message?.contains('Results:');
		Assert.isTrue(hasResults, 'Did not write results: ' + message);
	}

	// **** HELPER **** //
	/**
	 * @description Runs an update that MockDml fails, and catches its DmlException
	 */
	private static void failUpdate() {
		Lead record = DatabaseLayerLoggerTest.mockLead();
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
	 * @description Registers a Nebula logger as both plugins, with a fake CallableLogger in place of Nebula
	 * @param hasIgnoreOrigin Whether the fake has the ignoreOrigin action and databaseResultList argument
	 * @return The fake, which records each call
	 */
	private static FakeCallableLogger useFakeNebula(Boolean hasIgnoreOrigin) {
		FakeCallableLogger nebula = new FakeCallableLogger(hasIgnoreOrigin);
		DatabaseLayer.useMocks();
		DatabaseLayerLogger.Nebula logger = new DatabaseLayerLogger.Nebula(nebula);
		DatabaseLayer.Plugins.Dml = logger;
		DatabaseLayer.Plugins.Soql = logger;
		return nebula;
	}

	/**
	 * @description A DML request that counts each time JSON.serialize reads it
	 */
	private class CountingRequest extends Dml.Request {
		/** @description Counts each read in DatabaseLayerLoggerTest.numRequestReads **/
		public Integer readCount {
			get {
				DatabaseLayerLoggerTest.numRequestReads++;
				return DatabaseLayerLoggerTest.numRequestReads;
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
