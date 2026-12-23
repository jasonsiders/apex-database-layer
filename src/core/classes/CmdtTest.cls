@IsTest
private class CmdtTest {
	private static final SObjectType REAL_CMDT_OBJECT = DatabaseLayerParameter__mdt.SObjectType;

	// **** TESTS **** //
	@IsTest
	private static void shouldQueryWhatIsInOrg() {
		Cmdt.Repository repository = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT);

		Test.startTest();
		List<DatabaseLayerParameter__mdt> results = (List<DatabaseLayerParameter__mdt>) repository?.getAll()?.values();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not count towards query limits');
		Integer numSettings = DatabaseLayerParameter__mdt.getAll()?.size();
		Assert.areEqual(numSettings, results?.size(), 'Did not query what is in org');
	}

	@IsTest
	private static void shouldGetAllInstances() {
		List<DatabaseLayerParameter__mdt> settings = new List<DatabaseLayerParameter__mdt>{};
		Double randomCount = Math.random() * 10;
		Integer numRecords = Integer.valueOf(randomCount) + 1;
		for (Integer index = 0; index < numRecords; index++) {
			DatabaseLayerParameter__mdt setting = new DatabaseLayerParameter__mdt(
				DeveloperName = 'Test_Record_' + index
			);
			settings?.add(setting);
		}
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(settings);

		Test.startTest();
		List<DatabaseLayerParameter__mdt> results = (List<DatabaseLayerParameter__mdt>) DatabaseLayer.Cmdt
			?.ofType(REAL_CMDT_OBJECT)
			?.getAll()
			?.values();
		Test.stopTest();

		Assert.areEqual(numRecords, results?.size(), 'Wrong # of settings retrieved');
	}

	@IsTest
	private static void shouldMockCmdtRecords() {
		DatabaseLayerParameter__mdt setting = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record');
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting);
		Cmdt.Repository repository = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT);

		Test.startTest();
		Map<String, SObject> records = repository?.getAll();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not have used SOQL');
		Assert.areEqual(1, records?.size(), 'Wrong # of records');
	}

	@IsTest
	private static void shouldGetMockCmdtRecordByName() {
		DatabaseLayerParameter__mdt setting = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record');
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting);
		Cmdt.Repository repository = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT);
		String key = setting?.DeveloperName;

		Test.startTest();
		DatabaseLayerParameter__mdt matching = (DatabaseLayerParameter__mdt) repository?.getInstance(key);
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not have used SOQL');
		Assert.isNotNull(matching, 'Mock Record was not mapped');
		Assert.areEqual(setting?.DeveloperName, matching?.DeveloperName, 'Wrong DeveloperName');
	}

	@IsTest
	private static void shouldMockEmptyListOfRecords() {
		MockCmdt.mock(REAL_CMDT_OBJECT);
		// No further calls - `get` calls should return empty

		Test.startTest();
		Map<String, SObject> records = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT)?.getAll();
		Integer queryCount = Limits.getQueries();
		Test.stopTest();

		Assert.areEqual(0, queryCount, 'Should not have used SOQL');
		Assert.areEqual(0, records?.size(), 'Wrong # of records');
	}

	@IsTest
	private static void shouldRemoveSpecificMockRecordsByKey() {
		DatabaseLayerParameter__mdt setting1 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_1');
		DatabaseLayerParameter__mdt setting2 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_2');
		MockCmdt.Repository repository = MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting1)?.add(setting2);
		String key = setting1?.DeveloperName;

		Test.startTest();
		repository?.remove(key);
		Test.stopTest();

		Boolean hasKey = repository?.getAll()?.containsKey(key);
		Assert.isFalse(hasKey, 'Did not remove ' + key);
	}

	@IsTest
	private static void shouldRemoveSpecificMockRecordByItsValue() {
		DatabaseLayerParameter__mdt setting1 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_1');
		DatabaseLayerParameter__mdt setting2 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_2');
		MockCmdt.Repository repository = MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting1)?.add(setting2);

		Test.startTest();
		repository?.remove(setting1);
		Test.stopTest();

		String key = setting1?.DeveloperName;
		Boolean hasKey = repository?.getAll()?.containsKey(key);
		Assert.isFalse(hasKey, 'Did not remove ' + key);
	}

	@IsTest
	private static void shouldClearMockRecords() {
		DatabaseLayerParameter__mdt setting1 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_1');
		DatabaseLayerParameter__mdt setting2 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_2');
		MockCmdt.Repository repository = MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting1)?.add(setting2);

		Test.startTest();
		repository?.clear();
		Test.stopTest();

		Assert.areEqual(0, repository?.getAll()?.size(), 'Did not clear mock records');
	}

	@IsTest
	private static void shouldMapNamespacedRecordsByFullyQualifiedApiName() {
		DatabaseLayerParameter__mdt setting = (DatabaseLayerParameter__mdt) new MockRecord(REAL_CMDT_OBJECT)
			?.setField(DatabaseLayerParameter__mdt.NamespacePrefix, 'somenamespace')
			?.setField(DatabaseLayerParameter__mdt.DeveloperName, 'Test_Record')
			?.toSObject();
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting);
		String key = setting?.NamespacePrefix + '__' + setting?.DeveloperName;

		Test.startTest();
		DatabaseLayerParameter__mdt matching = (DatabaseLayerParameter__mdt) DatabaseLayer.Cmdt
			?.ofType(REAL_CMDT_OBJECT)
			?.getInstance(key);
		Test.stopTest();

		Assert.isNotNull(matching, 'Did not return matching record');
		Assert.areEqual(setting?.NamespacePrefix, matching?.NamespacePrefix, 'Wrong NamespacePrefix');
		Assert.areEqual(setting?.DeveloperName, matching?.DeveloperName, 'Wrong DeveloperName');
	}

	@IsTest
	private static void shouldClearRealRecordsWhenMockIsInstantiated() {
		DatabaseLayerParameter__mdt setting = CmdtTest.initMockSetting();
		String key = setting?.DeveloperName;
		SObject before = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT)?.getInstance(key);
		MockCmdt.mock(REAL_CMDT_OBJECT);

		Test.startTest();
		SObject after = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT)?.getInstance(key);
		Test.stopTest();

		Assert.isNotNull(before, 'Before: Did not find record');
		Assert.isNull(after, 'After: Did not clear mocked records');
	}

	@IsTest
	private static void shouldReturnNullInstanceIfOneDoesntExist() {
		// Mostly for coverage -- since we can't test with real CMDT records
		String key = 'There\'s no way this is a real key';

		Test.startTest();
		DatabaseLayerParameter__mdt instance = (DatabaseLayerParameter__mdt) DatabaseLayer.Cmdt
			?.ofType(REAL_CMDT_OBJECT)
			?.getInstance(key);
		Test.stopTest();

		Assert.isNull(instance, 'Invalid key returned an instance anyways?');
	}

	@IsTest
	private static void shouldHandleSuccessiveMockCallsToSameObject() {
		// Multiple mock() calls should *not* reset the mocked records:
		DatabaseLayerParameter__mdt setting1 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_1');
		DatabaseLayerParameter__mdt setting2 = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record_2');

		Test.startTest();
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting1);
		MockCmdt.mock(REAL_CMDT_OBJECT)?.add(setting2);
		Test.stopTest();

		Set<String> names = new Set<String>{ setting1?.DeveloperName, setting2?.DeveloperName };
		Set<String> mocked = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT)?.getAll()?.keySet();
		Assert.areEqual(names, mocked, 'Did not keep every mocked record');
	}

	@IsTest
	private static void shouldResetMetadataRetrieval() {
		MockCmdt.mock(REAL_CMDT_OBJECT);

		Test.startTest();
		MockCmdt.reset(REAL_CMDT_OBJECT);
		Test.stopTest();

		Cmdt.Repository repository = DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT);
		Assert.isNotInstanceOfType(repository, MockCmdt.Repository.class, 'Did not reset');
	}

	@IsTest
	private static void shouldUseCustomRepository() {
		DatabaseLayerParameter__mdt setting = CmdtTest.initMockSetting();
		CmdtTest.CustomRepository customRepository = new CmdtTest.CustomRepository(REAL_CMDT_OBJECT);
		MockCmdt.mock(REAL_CMDT_OBJECT)?.withRepository(customRepository);
		customRepository?.add(setting);

		Test.startTest();
		DatabaseLayerParameter__mdt instance = (DatabaseLayerParameter__mdt) customRepository?.getLastModified();
		Test.stopTest();

		Assert.areEqual(setting?.DeveloperName, instance?.DeveloperName, 'Wrong DeveloperName');
	}

	@IsTest
	private static void shouldCacheRecordsAfterTheFirstQuery() {
		// Loads DatabaseLayer first, which sets up the SOQL provider the repository queries with
		DatabaseLayer.Cmdt?.ofType(REAL_CMDT_OBJECT);
		CmdtTest.CountingRepository repository = new CmdtTest.CountingRepository(REAL_CMDT_OBJECT);

		Test.startTest();
		Map<String, SObject> first = repository?.getAll();
		Map<String, SObject> second = repository?.getAll();
		Test.stopTest();

		Assert.areEqual(1, repository?.numQueries, 'Did not cache the records');
		Assert.isTrue(first === second, 'Did not return the cached records');
	}

	// **** HELPER **** //
	/**
	 * @description Mocks the CMDT query itself, which callers don't do; tests of the real query path need it
	 * @return The record the mocked query returns
	 */
	private static DatabaseLayerParameter__mdt initMockSetting() {
		// Overrides the guardrail that keeps CMDT queries real when other queries are mocked
		Cmdt.soqlProvider = DatabaseLayer.Soql;
		DatabaseLayer.useMocks();
		DatabaseLayerParameter__mdt setting = new DatabaseLayerParameter__mdt(DeveloperName = 'Test_Record');
		List<DatabaseLayerParameter__mdt> results = new List<DatabaseLayerParameter__mdt>{ setting };
		MockSoql.setGlobalMock()?.withResults(results);
		// DatabaseLayer already cached the real records while loading its parameters
		MockCmdt.reset(REAL_CMDT_OBJECT);
		return setting;
	}

	/** @description Counts each query, to show which calls hit the database */
	private class CountingRepository extends Cmdt.Repository {
		/** @description The number of times this repository queried */
		private Integer numQueries;

		/**
		 * @description Starts with no queries counted
		 * @param objectType The SObjectType of the Custom Metadata Type
		 */
		private CountingRepository(SObjectType objectType) {
			super(objectType);
			this.numQueries = 0;
		}

		/**
		 * @description Counts the query, then runs it
		 * @return List of SObject records
		 */
		protected override List<SObject> queryAll() {
			this.numQueries++;
			return super.queryAll();
		}
	}

	/** @description A repository that queries on every call, and extends the Cmdt API with getLastModified */
	private class CustomRepository extends MockCmdt.Repository {
		/**
		 * @description Registers the repository for the type
		 * @param objectType The SObjectType of the Custom Metadata Type
		 */
		private CustomRepository(SObjectType objectType) {
			super(objectType);
		}

		/**
		 * @description Queries every call, in place of the cached records
		 * @return The records, by qualified API name
		 */
		public override Map<String, SObject> getAll() {
			List<SObject> records = this.queryAll();
			return this.mapByQualifiedApiName(records);
		}

		/**
		 * @description Reads one record through getAll, so it queries too
		 * @param qualifiedApiName The record's qualified API name
		 * @return The record, or null
		 */
		public override SObject getInstance(String qualifiedApiName) {
			return this.getAll()?.get(qualifiedApiName);
		}

		/**
		 * @description Shows a method that extends the Cmdt API for a specialized use case
		 * @return The Last Modified CMDT record
		 */
		public SObject getLastModified() {
			return this.buildQuery()
				?.addOrderBy('LastModifiedDate', Soql.SortDirection.DESCENDING)
				?.toSoql()
				?.queryFirst();
		}
	}
}
