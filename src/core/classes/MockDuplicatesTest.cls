@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.EmptyCatchBlock')
@IsTest
private class MockDuplicatesTest {
	private static final Contact DUPE_CONTACT;
	private static final Lead DUPE_LEAD;
	private static final Lead TEST_LEAD;

	static {
		DatabaseLayer.useMocks();
		TEST_LEAD = (Lead) new MockRecord(Schema.Lead.SObjectType)?.withId()?.toSObject();
		DUPE_LEAD = (Lead) new MockRecord(Schema.Lead.SObjectType)?.withId()?.toSObject();
		DUPE_CONTACT = (Contact) new MockRecord(Schema.Contact.SObjectType)?.withId()?.toSObject();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldUseBaseSimulatorByDefault() {
		Test.startTest();
		MockDuplicates.Simulator defaultSimulator = MockDuplicates.simulator;
		Test.stopTest();

		Assert.isInstanceOfType(defaultSimulator, MockDuplicates.BaseSimulator.class, 'Wrong type');
	}

	@IsTest
	private static void shouldUseCustomSimulator() {
		MockDuplicates.Simulator customSimulator = new MockDuplicatesTest.DummySimulator();

		Test.startTest();
		MockDuplicates.setMock(customSimulator);
		Test.stopTest();

		Assert.isInstanceOfType(MockDuplicates.simulator, MockDuplicatesTest.DummySimulator.class, 'Wrong type');
	}

	@IsTest
	private static void shouldReturnEmptyResultsByDefault() {
		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Assert.areEqual(0, result?.getErrors()?.size(), 'Wrong # of errors');
		Assert.areEqual(true, result?.isSuccess(), 'Wrong isSuccess value');
		Assert.areEqual(0, result?.getDuplicateResults()?.size(), 'Wrong # of DuplicateResults');
	}

	@IsTest
	private static void shouldReturnWithErrors() {
		MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.addError();

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Assert.areEqual(1, result?.getErrors()?.size(), 'Wrong # of errors');
		Assert.areEqual(false, result?.isSuccess(), 'Wrong isSuccess value');
		Assert.areEqual(0, result?.getDuplicateResults()?.size(), 'Wrong # of DuplicateResults');
	}

	@IsTest
	private static void shouldReturnWithSingleDuplicateResult() {
		MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.addRule()?.addMatch()?.addRecord();

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Assert.areEqual(0, result?.getErrors()?.size(), 'Wrong # of errors');
		Assert.areEqual(true, result?.isSuccess(), 'Wrong isSuccess value');
		List<Duplicates.DuplicateResult> duplicateResults = result?.getDuplicateResults();
		Assert.areEqual(1, duplicateResults?.size(), 'Wrong # of DuplicateResults');
		Duplicates.DuplicateResult duplicateResult = duplicateResults?.get(0);
		Assert.isTrue(duplicateResult?.allowSave, 'Wrong allowSave value');
		Boolean isMockDuplicateRule = duplicateResult?.duplicateRule?.startsWith('Mock_');
		Assert.isTrue(isMockDuplicateRule, 'Wrong duplicateRule: ' + duplicateResult?.duplicateRule);
		Assert.areEqual('Lead', duplicateResult?.duplicateRuleEntityType, 'Wrong duplicateRuleEntityType value');
		Assert.areEqual('Duplicate Alert', duplicateResult?.errorMessage, 'Wrong errorMessage value');
		List<Duplicates.MatchResult> matchResults = duplicateResult?.getMatchResults();
		Assert.areEqual(1, matchResults?.size(), 'Wrong # of MatchResults');
		Duplicates.MatchResult matchResult = matchResults?.get(0);
		Assert.areEqual('Lead', matchResult?.entityType, 'Wrong entityType value');
		Assert.areEqual(0, matchResult?.errors?.size(), 'Wrong # of MatchResult.errors');
		Assert.areEqual('MockMatchEngine', matchResult?.matchEngine, 'Wrong matchEngine value');
		Boolean isMockMatchRule = matchResult?.rule?.startsWith('Mock_') == true;
		String serializedMatch = JSON.serialize(matchResult);
		Assert.isTrue(isMockMatchRule, 'Wrong rule value: ' + matchResult?.rule + '\n' + serializedMatch);
		List<Duplicates.MatchRecord> matchRecords = matchResult?.getMatchRecords();
		Duplicates.MatchRecord matchRecord = matchRecords?.get(0);
		Assert.areEqual(100.0, matchRecord?.matchConfidence, 'Wrong matchConfidence');
		Assert.areEqual(0, matchRecord?.additionalInformation?.size(), 'Wrong # of additionalInformation');
		Assert.areEqual(0, matchRecord?.fieldDiffs?.size(), 'Wrong # of fieldDiffs');
		Assert.areEqual(Lead.SObjectType, matchRecord?.record?.Id?.getSObjectType(), 'Wrong type of record');
	}

	@IsTest
	private static void shouldReturnWithMultipleDuplicateResults() {
		MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.addRule()?.up()?.addRule();

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Assert.areEqual(2, result?.getDuplicateResults()?.size(), 'Wrong # of duplicate results');
	}

	@IsTest
	private static void shouldReturnWithMultipleMatchResults() {
		MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.addRule()?.addMatch()?.up()?.addMatch();

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		List<Duplicates.MatchResult> matchResults = result?.getDuplicateResults()?.get(0)?.getMatchResults();
		Assert.areEqual(2, matchResults?.size(), 'Wrong # of match results');
	}

	@IsTest
	private static void shouldReturnWithMultipleMatchRecords() {
		MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.addRule()?.addMatch()?.addRecord()?.up()?.addRecord();

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Duplicates.MatchResult matchResult = result?.getDuplicateResults()?.get(0)?.getMatchResults()?.get(0);
		Assert.areEqual(2, matchResult?.getSize(), 'Wrong # of match records');
		for (Duplicates.MatchRecord matchRecord : matchResult?.getMatchRecords()) {
			Assert.areEqual(
				Lead.SObjectType,
				matchRecord?.getRecord()?.Id?.getSObjectType(),
				'Wrong type of record matched'
			);
		}
	}

	@IsTest
	private static void shouldReturnWithDuplicatesOfDifferentSObjectTypes() {
		MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord(DUPE_CONTACT)
			?.up()
			?.addRecord(DUPE_LEAD);

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		List<Duplicates.MatchRecord> matchRecords = result
			?.getDuplicateResults()
			?.get(0)
			?.getMatchResults()
			?.get(0)
			?.getMatchRecords();
		Set<SObjectType> matchEntities = new Set<SObjectType>{};
		for (Duplicates.MatchRecord matchRecord : matchRecords) {
			SObjectType matchEntity = matchRecord?.getRecord()?.getSObjectType();
			matchEntities?.add(matchEntity);
		}
		Set<SObjectType> expectedEntities = new Set<SObjectType>{ Contact.SObjectType, Lead.SObjectType };
		Assert.areEqual(2, matchRecords?.size(), 'Wrong # of match records');
		Assert.areEqual(expectedEntities, matchEntities, 'Did not match one Contact and one Lead');
	}

	@IsTest
	private static void shouldReturnResultWithOptionalRuleDetails() {
		String customError = 'Whoa there!';
		String customRule = 'The_Golden_Rule';
		MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.setErrorMessage(customError)
			?.setRuleName(customRule)
			?.setSaveBehavior(MockDuplicates.SaveBehavior.BLOCK);

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Duplicates.DuplicateResult duplicateResult = result?.getDuplicateResults()?.get(0);
		Assert.areEqual(customRule, duplicateResult?.getDuplicateRule(), 'Wrong duplicate rule');
		Assert.areEqual(customError, duplicateResult?.getErrorMessage(), 'Wrong error message');
		Assert.areEqual(false, duplicateResult?.isAllowSave(), 'Wrong allowSave');
	}

	@IsTest
	private static void shouldReturnWithOptionalMatchDetails() {
		String customEngine = 'Ferrari';
		String customRule = 'Murphy_s_Law';
		MockDuplicates.DiffType diffType = MockDuplicates.DiffType.IS_DIFFERENT;
		MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.setMatchEngine(customEngine)
			?.setRuleName(customRule)
			?.addRecord()
			?.addAdditionalInfo('foo', 'bar')
			?.up()
			?.addFieldDiff(Lead.Email, diffType);

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
		Test.stopTest();

		Duplicates.MatchResult matchResult = result?.getDuplicateResults()?.get(0)?.getMatchResults()?.get(0);
		Assert.areEqual(customEngine, matchResult?.getMatchEngine(), 'Wrong match engine');
		Assert.areEqual(customRule, matchResult?.getRule(), 'Wrong match rule');
		Assert.areEqual(1, matchResult?.getMatchRecords()?.size(), 'Wrong # of match records');
		Duplicates.MatchRecord matchRecord = matchResult?.getMatchRecords()?.get(0);
		List<Duplicates.AdditionalInformationMap> additionalInformation = matchRecord?.getAdditionalInformation();
		Assert.areEqual(1, additionalInformation?.size(), 'Wrong # of additional informations');
		Duplicates.AdditionalInformationMap informationMap = additionalInformation?.get(0);
		Assert.areEqual('foo', informationMap?.getName(), 'Wrong AdditionalInformationMap.name');
		Assert.areEqual('bar', informationMap?.getValue(), 'Wrong AdditionalInformationMap.value');
		List<Duplicates.FieldDiff> fieldDiffs = matchRecord?.getFieldDiffs();
		Assert.areEqual(1, fieldDiffs?.size(), 'Wrong # of field diffs');
		Duplicates.FieldDiff fieldDiff = fieldDiffs?.get(0);
		String expectedDifference = diffType.name()?.removeStart('IS_');
		Assert.areEqual(Lead.Email.toString(), fieldDiff?.getName(), 'Wrong FieldDiff.name');
		Assert.areEqual(expectedDifference, fieldDiff?.getDifference(), 'Wrong FieldDiff.difference');
	}

	@IsTest
	private static void shouldClearMatches() {
		MockDuplicates.DuplicateResult duplicateRule = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule();
		duplicateRule?.addMatch();
		duplicateRule?.addMatch();

		Test.startTest();
		duplicateRule?.clearMatches();
		Test.stopTest();

		Assert.areEqual(0, duplicateRule?.getMatchResults()?.size(), 'Did not clear match results');
	}

	@IsTest
	private static void shouldClearDuplicateResults() {
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()?.withResults(Lead.SObjectType);
		result?.addRule();
		result?.addRule();

		Test.startTest();
		result?.clearDuplicateResults();
		Test.stopTest();

		Assert.areEqual(0, result?.getDuplicateResults()?.size(), 'Did not clear duplicate results');
	}

	@IsTest
	private static void shouldClearDuplicateResultErrors() {
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()?.withResults(Lead.SObjectType);
		result?.addError();

		Test.startTest();
		result?.clearErrors();
		Test.stopTest();

		Assert.areEqual(0, result?.getErrors()?.size(), 'Did not clear errors from duplicate result');
	}

	@IsTest
	private static void shouldClearAdditionalInfos() {
		MockDuplicates.MatchRecord matchRecord = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord();
		matchRecord?.addAdditionalInfo('key1', 'value1');
		matchRecord?.addAdditionalInfo('key2', 'value2');

		Test.startTest();
		matchRecord?.clearAdditionalInfo();
		Test.stopTest();

		Assert.areEqual(0, matchRecord?.getAdditionalInformation()?.size(), 'Did not clear additional infos');
	}

	@IsTest
	private static void shouldClearFieldDiffs() {
		MockDuplicates.MatchRecord matchRecord = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord();
		matchRecord?.addFieldDiff(Lead.Email, MockDuplicates.DiffType.IS_DIFFERENT);
		matchRecord?.addFieldDiff(Lead.FirstName, MockDuplicates.DiffType.IS_SAME);

		Test.startTest();
		matchRecord?.clearFieldDiffs();
		Test.stopTest();

		Assert.areEqual(0, matchRecord?.getFieldDiffs()?.size(), 'Did not clear field diffs');
	}

	@IsTest
	private static void shouldClearMatchResultErrors() {
		MockDuplicates.MatchResult matchResult = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch();
		matchResult?.addError();

		Test.startTest();
		matchResult?.clearErrors();
		Test.stopTest();

		Assert.areEqual(0, matchResult?.getErrors()?.size(), 'Did not clear errors from match result');
	}

	@IsTest
	private static void shouldClearMatchRecords() {
		MockDuplicates.MatchResult matchResult = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch();
		matchResult?.addRecord();
		matchResult?.addRecord();

		Test.startTest();
		matchResult?.clearRecords();
		Test.stopTest();

		Assert.areEqual(0, matchResult?.getMatchRecords()?.size(), 'Did not clear match records');
	}

	@IsTest
	private static void shouldNavigateToParentLevels() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord()
			?.addAdditionalInfo('foo', 'bar')
			?.up()
			?.addFieldDiff(Lead.Email, MockDuplicates.DiffType.IS_SAME)
			?.up()
			?.up()
			?.up()
			?.up();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldNavigateToTopLevelFromAdditionalInfos() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord()
			?.addAdditionalInfo('foo', 'bar')
			?.toTop();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldNavigateToTopLevelFromDuplicateResult() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.toTop();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldNavigateToTopLevelFromFieldDiff() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord()
			?.addFieldDiff(Lead.Email, MockDuplicates.DiffType.IS_DIFFERENT)
			?.toTop();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldNavigateToTopLevelFromMatchRecord() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord()
			?.toTop();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldNavigateToTopLevelFromMatchResult() {
		Integer expected = MockDuplicates.setMock()?.withResults(Lead.SObjectType)?.hashCode();

		Test.startTest();
		MockDuplicates.FindDuplicatesResult result = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.toTop();
		Test.stopTest();

		Assert.areEqual(expected, result?.hashCode(), 'Navigated to wrong result');
	}

	@IsTest
	private static void shouldHaveNoDatacloudTypeForAMockAdditionalInformationMap() {
		MockDuplicates.AdditionalInformationMap informationMap = MockDuplicates.setMock()
			?.withResults(Lead.SObjectType)
			?.addRule()
			?.addMatch()
			?.addRecord()
			?.addAdditionalInfo('foo', 'bar');

		Test.startTest();
		Datacloud.AdditionalInformationMap nativeMap = informationMap?.toDatacloudType();
		Test.stopTest();

		Assert.isNull(nativeMap, 'A mock has no native Datacloud result');
	}

	@IsTest
	private static void shouldThrowExceptionIfEmptyRecords() {
		// The standard Datacloud.FindDuplicates.findDuplicates method requires at least 1 record
		List<SObject> records = new List<SObject>{};

		Test.startTest();
		try {
			DatabaseLayer.Duplicates.findDuplicates(records);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowExceptionIfNullRecords() {
		// The standard Datacloud.FindDuplicates.findDuplicates method requires at least 1 record
		List<SObject> records = null;

		Test.startTest();
		try {
			DatabaseLayer.Duplicates.findDuplicates(records);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowExceptionIfMoreThan50Records() {
		// The standard Datacloud.FindDuplicates.findDuplicates method does not allow more than 50 records at a time
		List<SObject> records = new List<SObject>{};
		for (Integer index = 0; index < 51; index++) {
			Account record = new Account();
			records?.add(record);
		}

		Test.startTest();
		try {
			DatabaseLayer.Duplicates.findDuplicates(records);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowExceptionIfMixedSObjectTypes() {
		List<SObject> records = new List<SObject>{ new Account(), new Contact() };

		Test.startTest();
		try {
			DatabaseLayer.Duplicates.findDuplicates(records);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowCustomInjectedException() {
		MockDuplicates.setMock()?.withException();

		Test.startTest();
		try {
			DatabaseLayer.Duplicates.findDuplicates(TEST_LEAD);
			Assert.fail('Did not throw a System.HandledException');
		} catch (System.HandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	// **** HELPER **** //
	/** @description A simulator that returns nothing, to test that setMock swaps in a custom simulator */
	private class DummySimulator implements MockDuplicates.Simulator {
		/**
		 * @description Returns null, since only the simulator's type matters to the test
		 * @param record Each record in the findDuplicates call
		 * @return A null MockDuplicates.FindDuplicatesResult object
		 */
		public MockDuplicates.FindDuplicatesResult simulate(SObject record) {
			return null;
		}
	}
}
