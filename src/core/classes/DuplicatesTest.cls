/**
 * @description Tests for Duplicates wrapper functionality
 * Note: Full integration tests require Datacloud API access and duplicate rules configured in the org
 */
@IsTest
private class DuplicatesTest {
	private static final String TEST_ACCOUNT_NAME;
	private static final String TEST_CITY;
	private static final String TEST_STREET;
	private static final String TEST_ZIP;
	private static List<Account> testAccounts {
		get {
			testAccounts = testAccounts ?? [SELECT Id FROM Account LIMIT 3];
			return testAccounts;
		}
		private set;
	}

	static {
		TEST_ACCOUNT_NAME = 'Doe Enterprises, LLC';
		TEST_CITY = 'Walla Walla';
		TEST_STREET = '1234 Main St.';
		TEST_ZIP = '98765';
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldFindDuplicatesForMultipleRecords() {
		List<Account> accounts = testAccounts;

		Test.startTest();
		List<Duplicates.FindDuplicatesResult> results = DatabaseLayer.Duplicates.findDuplicates(accounts);
		Test.stopTest();

		Assert.areEqual(accounts?.size(), results?.size(), 'Wrong # of FindDuplicatesResults');
		for (Duplicates.FindDuplicatesResult result : results) {
			DuplicatesTest.assertFindResultIsCorrect(result);
		}
	}

	@IsTest
	private static void shouldFindDuplicatesForMultipleIds() {
		Set<Id> testAccountIds = new Map<Id, Account>(testAccounts)?.keySet();

		Test.startTest();
		List<Duplicates.FindDuplicatesResult> results = DatabaseLayer.Duplicates.findDuplicates(testAccountIds);
		Test.stopTest();

		Assert.areEqual(testAccountIds?.size(), results?.size(), 'Wrong # of FindDuplicatesResults');
		for (Duplicates.FindDuplicatesResult result : results) {
			DuplicatesTest.assertFindResultIsCorrect(result);
		}
	}

	@IsTest
	private static void shouldFindDuplicatesForSingleRecord() {
		Account testAccount = testAccounts?.get(0);

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(testAccount);
		Test.stopTest();

		Assert.isNotNull(result, 'Did not return a FindDuplicatesResult');
		DuplicatesTest.assertFindResultIsCorrect(result);
	}

	@IsTest
	private static void shouldFindDuplicatesForSingleId() {
		Id testAccountId = testAccounts?.get(0)?.Id;

		Test.startTest();
		Duplicates.FindDuplicatesResult result = DatabaseLayer.Duplicates.findDuplicates(testAccountId);
		Test.stopTest();

		Assert.isNotNull(result, 'Did not return a FindDuplicatesResult');
		DuplicatesTest.assertFindResultIsCorrect(result);
	}

	// **** HELPER **** //
	/** @description Inserts two identical Accounts, which would normally trip the standard duplicate rules */
	@TestSetup
	private static void insertDuplicateAccounts() {
		Account account = new Account(
			BillingCity = TEST_CITY,
			BillingPostalCode = TEST_ZIP,
			BillingStreet = TEST_STREET,
			Name = TEST_ACCOUNT_NAME,
			ShippingCity = TEST_CITY,
			ShippingPostalCode = TEST_ZIP,
			ShippingStreet = TEST_STREET
		);
		Account duplicate = account?.clone();
		List<Account> accounts = new List<Account>{ account, duplicate };
		Database.DmlOptions options = DuplicatesTest.initDmlOptions();
		// From API 67.0 DML defaults to user mode, so system mode keeps the running user's FLS out of it:
		Database.insert(accounts, options, System.AccessLevel.SYSTEM_MODE);
	}

	/**
	 * @description Saves the Accounts despite the duplicate rules they trip
	 * @return The options for inserting the duplicate Accounts
	 */
	private static Database.DmlOptions initDmlOptions() {
		Database.DmlOptions options = new Database.DmlOptions();
		options.DuplicateRuleHeader.allowSave = true;
		// DmlOptions default to partial success; fail setup loudly if the subscriber org rejects the fixture:
		options.OptAllOrNone = true;
		return options;
	}

	/**
	 * @description Checks that a wrapper and everything under it match the native Datacloud result it wraps
	 * @param findResult The wrapper to check
	 */
	private static void assertFindResultIsCorrect(Duplicates.FindDuplicatesResult findResult) {
		Datacloud.FindDuplicatesResult nativeFindResult = findResult?.toDatacloudType();
		Assert.isNotNull(nativeFindResult, 'Missing underlying Datacloud.FindDuplicatesResult');
		Assert.areEqual(
			nativeFindResult?.getErrors()?.size(),
			findResult?.getErrors()?.size(),
			'Wrong # of getErrors() values'
		);
		Assert.areEqual(nativeFindResult?.isSuccess(), findResult?.isSuccess(), 'Wrong isSuccess() value');
		List<Duplicates.DuplicateResult> duplicateResults = findResult?.getDuplicateResults();
		Assert.areEqual(
			nativeFindResult?.getDuplicateResults()?.size(),
			duplicateResults?.size(),
			'Wrong # of DuplicateResults'
		);
		for (Duplicates.DuplicateResult duplicateResult : duplicateResults) {
			DuplicatesTest.assertDuplicateResultIsCorrect(duplicateResult);
		}
	}

	/**
	 * @description Checks that a DuplicateResult and its match results match the native result
	 * @param duplicateResult The wrapper to check
	 */
	private static void assertDuplicateResultIsCorrect(Duplicates.DuplicateResult duplicateResult) {
		Datacloud.DuplicateResult nativeDuplicateResult = duplicateResult?.toDatacloudType();
		Assert.isNotNull(nativeDuplicateResult, 'Missing underlying Datacloud.DuplicateResult');
		Assert.areEqual(
			nativeDuplicateResult?.getDuplicateRule(),
			duplicateResult?.getDuplicateRule(),
			'Wrong getDuplicateRule() value'
		);
		Assert.areEqual(
			nativeDuplicateResult?.getDuplicateRuleEntityType(),
			duplicateResult?.getDuplicateRuleEntityType(),
			'Wrong getDuplicateRuleEntityType() value'
		);
		Assert.areEqual(
			nativeDuplicateResult?.getErrorMessage(),
			duplicateResult?.getErrorMessage(),
			'Wrong getErrorMessage() value'
		);
		Assert.areEqual(
			nativeDuplicateResult?.isAllowSave(),
			duplicateResult?.isAllowSave(),
			'Wrong isAllowSave() value'
		);
		List<Duplicates.MatchResult> matchResults = duplicateResult?.getMatchResults();
		Assert.areEqual(
			nativeDuplicateResult?.getMatchResults()?.size(),
			matchResults?.size(),
			'Wrong # of MatchResults'
		);
		for (Duplicates.MatchResult matchResult : matchResults) {
			DuplicatesTest.assertMatchResultIsCorrect(matchResult);
		}
	}

	/**
	 * @description Checks that a MatchResult and its match records match the native result
	 * @param matchResult The wrapper to check
	 */
	private static void assertMatchResultIsCorrect(Duplicates.MatchResult matchResult) {
		Datacloud.MatchResult nativeMatchResult = matchResult?.toDatacloudType();
		Assert.isNotNull(nativeMatchResult, 'Missing underlying Datacloud.MatchResult');
		Assert.areEqual(
			nativeMatchResult?.getEntityType(),
			matchResult?.getEntityType(),
			'Wrong getEntityType() value'
		);
		Assert.areEqual(
			nativeMatchResult?.getErrors()?.size(),
			matchResult?.getErrors()?.size(),
			'Wrong # of getErrors() values'
		);
		Assert.areEqual(
			nativeMatchResult?.getMatchEngine(),
			matchResult?.getMatchEngine(),
			'Wrong getMatchEngine() value'
		);
		Assert.areEqual(nativeMatchResult?.getRule(), matchResult?.getRule(), 'Wrong getRule() value');
		Assert.areEqual(nativeMatchResult?.getSize(), matchResult?.getSize(), 'Wrong getSize() value');
		Assert.areEqual(nativeMatchResult?.isSuccess(), matchResult?.isSuccess(), 'Wrong isSuccess() value');
		List<Duplicates.MatchRecord> matchRecords = matchResult?.getMatchRecords();
		Assert.areEqual(nativeMatchResult?.getMatchRecords()?.size(), matchRecords?.size(), 'Wrong # of MatchRecords');
		for (Duplicates.MatchRecord matchRecord : matchRecords) {
			DuplicatesTest.assertMatchRecordIsCorrect(matchRecord);
		}
	}

	/**
	 * @description Checks that a MatchRecord, its additional information, and its field diffs match the native record
	 * @param matchRecord The wrapper to check
	 */
	private static void assertMatchRecordIsCorrect(Duplicates.MatchRecord matchRecord) {
		Datacloud.MatchRecord nativeMatchRecord = matchRecord?.toDatacloudType();
		Assert.isNotNull(nativeMatchRecord, 'Missing underlying Datacloud.MatchRecord');
		Assert.areEqual(
			nativeMatchRecord?.getMatchConfidence(),
			matchRecord?.getMatchConfidence(),
			'Wrong getMatchConfidence() value'
		);
		Assert.areEqual(nativeMatchRecord?.getRecord()?.Id, matchRecord?.getRecord()?.Id, 'Wrong getRecord() value');
		List<Duplicates.AdditionalInformationMap> additionalInformation = matchRecord?.getAdditionalInformation();
		Assert.areEqual(
			nativeMatchRecord?.getAdditionalInformation()?.size(),
			additionalInformation?.size(),
			'Wrong # of AdditionalInformationMaps'
		);
		for (Duplicates.AdditionalInformationMap informationMap : additionalInformation) {
			DuplicatesTest.assertAdditionalInformationIsCorrect(informationMap);
		}
		List<Duplicates.FieldDiff> fieldDiffs = matchRecord?.getFieldDiffs();
		Assert.areEqual(nativeMatchRecord?.getFieldDiffs()?.size(), fieldDiffs?.size(), 'Wrong # of FieldDiffs');
		for (Duplicates.FieldDiff fieldDiff : fieldDiffs) {
			DuplicatesTest.assertFieldDiffIsCorrect(fieldDiff);
		}
	}

	/**
	 * @description Checks that an AdditionalInformationMap matches the native map
	 * @param informationMap The wrapper to check
	 */
	private static void assertAdditionalInformationIsCorrect(Duplicates.AdditionalInformationMap informationMap) {
		Datacloud.AdditionalInformationMap nativeInformationMap = informationMap?.toDatacloudType();
		Assert.isNotNull(nativeInformationMap, 'Missing underlying Datacloud.AdditionalInformationMap');
		Assert.areEqual(nativeInformationMap?.getName(), informationMap?.getName(), 'Wrong getName() value');
		Assert.areEqual(nativeInformationMap?.getValue(), informationMap?.getValue(), 'Wrong getValue() value');
	}

	/**
	 * @description Checks that a FieldDiff matches the native diff
	 * @param fieldDiff The wrapper to check
	 */
	private static void assertFieldDiffIsCorrect(Duplicates.FieldDiff fieldDiff) {
		Datacloud.FieldDiff nativeFieldDiff = fieldDiff?.toDatacloudType();
		Assert.isNotNull(nativeFieldDiff, 'Missing underlying Datacloud.FieldDiff');
		Assert.areEqual(nativeFieldDiff?.getDifference(), fieldDiff?.getDifference(), 'Wrong getDifference() value');
		Assert.areEqual(nativeFieldDiff?.getName(), fieldDiff?.getName(), 'Wrong getName() value');
	}
}
