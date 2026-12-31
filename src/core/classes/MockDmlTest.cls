@IsTest
private class MockDmlTest {
	private static final Integer TEST_SIZE;

	static {
		TEST_SIZE = 20;
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.useMockDml();
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldMockLeadConvert() {
		String convertedStatus = 'Foo!';
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(TEST_SIZE, convertedStatus);

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml?.doConvert(leadsToConvert);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		MockDmlTest.assertLeadsConverted(leadsToConvert, results);
		for (Database.LeadConvertResult result : results) {
			MockDmlTest.assertConvertedWithNewRecords(result, convertedStatus);
		}
	}

	@IsTest
	private static void shouldMockConvertWithNoOpportunity() {
		Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert('Foo');
		leadToConvert?.setDoNotCreateOpportunity(true);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert);
		Test.stopTest();

		Assert.isTrue(result?.isSuccess(), 'Did not succeed');
		Assert.isNull(result?.getOpportunityId(), 'Should not have a ConvertedOpportunityId');
	}

	@IsTest
	private static void shouldMockLeadConvertWithExistingRecords() {
		Id accountId = MockRecord.initRecordId(Account.SObjectType);
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(TEST_SIZE, 'Foo!');
		for (Database.LeadConvert leadToConvert : leadsToConvert) {
			leadToConvert?.setAccountId(accountId);
		}

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml?.doConvert(leadsToConvert);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		MockDmlTest.assertLeadsConverted(leadsToConvert, results);
		for (Integer index = 0; index < results?.size(); index++) {
			MockDmlTest.assertConvertedWithExistingAccount(leadsToConvert?.get(index), results?.get(index));
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfMissingLeadIdOnConvert() {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>{};
		for (Integer index = 0; index < TEST_SIZE; index++) {
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(null, 'Foo!');
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('An error was not thrown for missing Lead Id');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
	}

	@IsTest
	private static void shouldThrowExceptionIfMissingLeadStatusConvert() {
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(TEST_SIZE, null);

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('An error was not thrown for missing converted status');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorInjectedOnConvert() {
		MockDml.shouldFail();
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(TEST_SIZE, 'Some Status');

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> convertedLeads = MockDml.CONVERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, convertedLeads?.size(), 'Wrong # of converted records');
	}

	@IsTest
	private static void shouldUndoEarlierConversionsIfALaterLeadFailsWithAllOrNone() {
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(3, 'Some Status');
		Id failingLeadId = leadsToConvert?.get(1)?.getLeadId();
		MockDml.ConditionalFailure failure = new MockDmlTest.FailureByFieldValue('Id', failingLeadId);
		MockDml.shouldFailIf(failure);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doConvert(leadsToConvert);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();

		List<SObject> convertedLeads = MockDml.CONVERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, convertedLeads?.size(), 'Kept converted leads');
		List<SObject> insertedAccounts = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.areEqual(0, insertedAccounts?.size(), 'Kept created accounts');
		List<SObject> insertedContacts = MockDml.INSERTED?.getRecords(Contact.SObjectType);
		Assert.areEqual(0, insertedContacts?.size(), 'Kept created contacts');
		List<SObject> insertedOpportunities = MockDml.INSERTED?.getRecords(Opportunity.SObjectType);
		Assert.areEqual(0, insertedOpportunities?.size(), 'Kept created opportunities');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnConvert() {
		List<Database.LeadConvert> leadsToConvert = MockDmlTest.initLeadConverts(TEST_SIZE, 'Some Status');
		MockDml.shouldFail();

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml.doConvert(leadsToConvert, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leadsToConvert?.size(), results?.size(), 'Wrong # of results');
		List<SObject> convertedLeads = MockDml.CONVERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, convertedLeads?.size(), 'Wrong # of converted records');
		for (Database.LeadConvertResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
		}
	}

	@IsTest
	private static void shouldMockDelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDelete(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> deletedLeads = MockDml.DELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), deletedLeads?.size(), 'Wrong # of deleted records');
		MockDmlTest.assertDeletesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockDeleteAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDeleteAsync(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> deletedLeads = MockDml.DELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), deletedLeads?.size(), 'Wrong # of deleted records');
		MockDmlTest.assertDeletesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockDeleteImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDeleteImmediate(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> deletedLeads = MockDml.DELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), deletedLeads?.size(), 'Wrong # of deleted records');
		MockDmlTest.assertDeletesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockEmptyRecycleBin() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		DatabaseLayer.Dml?.doDelete(leads);

		Test.startTest();
		List<Database.EmptyRecycleBinResult> results = DatabaseLayer.Dml?.emptyRecycleBin(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> purgedLeads = MockDml.PURGED?.getRecords(Lead.SObjectType);
		Assert.areEqual(results?.size(), purgedLeads?.size(), 'Wrong # purged');
		for (Database.EmptyRecycleBinResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnDelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDelete(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> deletedLeads = MockDml.DELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, deletedLeads?.size(), 'Wrong # of deleted records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnDelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml.doDelete(leads, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> deletedLeads = MockDml.DELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, deletedLeads?.size(), 'Wrong # of deleted records');
		for (Database.DeleteResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockInsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doInsert(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> insertedLeads = MockDml.INSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), insertedLeads?.size(), 'Wrong # of inserted records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockInsertAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doInsertAsync(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> insertedLeads = MockDml.INSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), insertedLeads?.size(), 'Wrong # of inserted records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockInsertImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doInsertImmediate(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> insertedLeads = MockDml.INSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), insertedLeads?.size(), 'Wrong # of inserted records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnInsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> insertedLeads = MockDml.INSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, insertedLeads?.size(), 'Wrong # of inserted records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnInsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doInsert(leads, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> insertedLeads = MockDml.INSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, insertedLeads?.size(), 'Wrong # of inserted records');
		for (Database.SaveResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areEqual(null, result?.getId(), 'Insert failed, but has an Id?');
		}
	}

	@IsTest
	private static void shouldRegisterNothingIfAnyRecordFailsWithAllOrNone() {
		List<Account> accounts = MockDmlTest.initAccountsWithOneBad();

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(accounts);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();

		List<SObject> insertedAccounts = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.areEqual(0, insertedAccounts?.size(), 'Registered records');
		for (Account account : accounts) {
			Assert.isNull(account?.Id, 'Assigned an Id to ' + account?.Name);
		}
	}

	@IsTest
	private static void shouldRegisterOnlyPassingRecordsWithoutAllOrNone() {
		List<Account> accounts = MockDmlTest.initAccountsWithOneBad();

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doInsert(accounts, false);
		Test.stopTest();

		Assert.isTrue(results?.get(0)?.isSuccess(), 'First record failed');
		Assert.isFalse(results?.get(1)?.isSuccess(), 'Second record succeeded');
		Assert.isTrue(results?.get(2)?.isSuccess(), 'Third record failed');
		List<SObject> insertedAccounts = MockDml.INSERTED?.getRecords(Account.SObjectType);
		Assert.areEqual(2, insertedAccounts?.size(), 'Wrong # of inserted records');
		Boolean firstWasProcessed = MockDml.INSERTED?.wasProcessed(accounts?.get(0));
		Boolean thirdWasProcessed = MockDml.INSERTED?.wasProcessed(accounts?.get(2));
		Assert.isTrue(firstWasProcessed, 'Did not register the first record');
		Assert.isTrue(thirdWasProcessed, 'Did not register the third record');
		Assert.isNull(accounts?.get(1)?.Id, 'Assigned an Id to the failed record');
	}

	@IsTest
	private static void shouldFailInsertOfRecordWithId() {
		Account account = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		System.DmlException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(account);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException error) {
			caught = error;
		}
		Test.stopTest();

		String message = caught?.getMessage();
		Boolean isExpectedError = message?.contains('cannot specify Id in an insert call');
		Boolean wasProcessed = MockDml.INSERTED?.wasProcessed(account);
		Assert.isTrue(isExpectedError, 'Wrong error: ' + message);
		Assert.isFalse(wasProcessed, 'Registered the record');
	}

	@IsTest
	private static void shouldMockPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doPublish(events);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(events?.size(), results?.size(), 'Wrong # of results');
		List<SObject> publishedEvents = MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType);
		Assert.areEqual(events?.size(), publishedEvents?.size(), 'Wrong # of published records');
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldNotPublishIfErrorOnPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		DatabaseLayer.Dml.doPublish(events);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> publishedEvents = MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType);
		Assert.areEqual(0, publishedEvents?.size(), 'Wrong # of published records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorOnPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doPublish(events);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(events?.size(), results?.size(), 'Wrong # of results');
		List<SObject> publishedEvents = MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType);
		Assert.areEqual(0, publishedEvents?.size(), 'Wrong # of published records');
		for (Database.SaveResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockUndelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.UndeleteResult> results = DatabaseLayer.Dml?.doUndelete(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> undeletedLeads = MockDml.UNDELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), undeletedLeads?.size(), 'Wrong # of undeleted records');
		for (Database.UndeleteResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnUndelete() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUndelete(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> undeletedLeads = MockDml.UNDELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, undeletedLeads?.size(), 'Wrong # of undeleted records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUndelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.UndeleteResult> results = DatabaseLayer.Dml.doUndelete(leads, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> undeletedLeads = MockDml.UNDELETED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, undeletedLeads?.size(), 'Wrong # of undeleted records');
		for (Database.UndeleteResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockUpdate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdate(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), updatedLeads?.size(), 'Wrong # of updated records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockUpdateAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdateAsync(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), updatedLeads?.size(), 'Wrong # of updated records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldMockUpdateImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdateImmediate(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), updatedLeads?.size(), 'Wrong # of updated records');
		MockDmlTest.assertSavesSucceeded(leads, results);
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnUpdate() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdate(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, updatedLeads?.size(), 'Wrong # of updated records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUpdate() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doUpdate(leads, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, updatedLeads?.size(), 'Wrong # of updated records');
		for (Database.SaveResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfUpdatingRecordWithoutId() {
		Account accountWithoutId = new Account(Name = 'No Id');
		System.DmlException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdate(accountWithoutId);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException error) {
			caught = error;
		}
		Test.stopTest();

		String message = caught?.getMessage();
		Boolean isExpectedError = message?.contains('Id not specified in an update call');
		Assert.isTrue(isExpectedError, 'Wrong error: ' + message);
		Assert.isNull(accountWithoutId?.Id, 'Assigned an Id');
		List<SObject> updatedAccounts = MockDml.UPDATED?.getRecords(Account.SObjectType);
		Assert.areEqual(0, updatedAccounts?.size(), 'Registered the record');
	}

	@IsTest
	private static void shouldFailSilentlyIfUpdatingRecordWithoutIdAndNotAllOrNone() {
		Account accountWithoutId = new Account(Name = 'No Id');
		List<Account> accounts = new List<Account>{ accountWithoutId };

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(accounts, false)?.get(0);
		Test.stopTest();

		Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
		String message = result?.getErrors()?.get(0)?.getMessage();
		Assert.areEqual('Id not specified in an update call', message, 'Wrong error');
		List<SObject> updatedAccounts = MockDml.UPDATED?.getRecords(Account.SObjectType);
		Assert.areEqual(0, updatedAccounts?.size(), 'Registered the record');
	}

	@IsTest
	private static void shouldMockUpsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.UpsertResult> results = DatabaseLayer.Dml?.doUpsert(leads);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> upsertedLeads = MockDml.UPSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(leads?.size(), upsertedLeads?.size(), 'Wrong # of upserted records');
		for (Database.UpsertResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldReportWhetherUpsertCreatedEachRecord() {
		Account newAccount = new Account(Name = 'New');
		Account existingAccount = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		List<Account> accounts = new List<Account>{ newAccount, existingAccount };

		Test.startTest();
		List<Database.UpsertResult> results = DatabaseLayer.Dml.doUpsert(accounts);
		Test.stopTest();

		Assert.isTrue(results?.get(0)?.isCreated(), 'New record was not created');
		Assert.isFalse(results?.get(1)?.isCreated(), 'Existing record was created');
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnUpsert() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpsert(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception expected) {
			// As expected...
		}
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		List<SObject> upsertedLeads = MockDml.UPSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, upsertedLeads?.size(), 'Wrong # of upserted records');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUpsert() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.UpsertResult> results = DatabaseLayer.Dml.doUpsert(leads, false);
		Integer numDmlStatements = Limits.getDmlStatements();
		Test.stopTest();

		Assert.areEqual(0, numDmlStatements, 'Performed actual DML');
		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		List<SObject> upsertedLeads = MockDml.UPSERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(0, upsertedLeads?.size(), 'Wrong # of upserted records');
		for (Database.UpsertResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldProvideUsefulInformationAboutProcessedRecords() {
		Lead testLead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
		testLead.Company = 'Credicor Inc.';
		Lead otherLead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();

		Test.startTest();
		DatabaseLayer.Dml?.doUpdate(testLead);
		Test.stopTest();

		Boolean wasProcessed = MockDml.UPDATED?.wasProcessed(testLead);
		Lead updatedLead = (Lead) MockDml.UPDATED?.get(testLead);
		List<SObject> updatedLeads = MockDml.UPDATED?.getRecords(Lead.SObjectType);
		Boolean otherWasProcessed = MockDml.UPDATED?.wasProcessed(otherLead);
		SObject otherUpdatedLead = MockDml.UPDATED?.get(otherLead);
		Assert.isTrue(wasProcessed, 'Lead was not processed');
		Assert.areNotEqual(null, updatedLead, 'Lead was not updated');
		Assert.areEqual(testLead?.Company, updatedLead?.Company, 'Did not update Company');
		Assert.areEqual(1, updatedLeads?.size(), 'Wrong # of lead updates');
		Assert.isFalse(otherWasProcessed, 'Should not have been processed');
		Assert.isNull(otherUpdatedLead, 'Returned a lead that was not processed');
	}

	@IsTest
	private static void shouldEraseAllHistories() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		DatabaseLayer.Dml?.doUpdate(leads);

		Test.startTest();
		MockDml.eraseAllHistories();
		Test.stopTest();

		Assert.isTrue(MockDml.UPDATED?.getAll()?.isEmpty(), 'Did not reset history');
	}

	@IsTest
	private static void shouldInjectCustomFailureLogic() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		MockDml.ConditionalFailure failure = new MockDmlTest.ExampleFailure(
			Dml.Operation.DO_UPDATE,
			Account.SObjectType
		);
		MockDml.shouldFailIf(failure);
		List<Database.SaveResult> insertResults = DatabaseLayer.Dml.doInsert(accounts);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdate(accounts);
			Assert.fail('Did not throw an error');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();

		Assert.isTrue(insertResults?.get(0)?.isSuccess(), 'Failed an operation the failure does not cover');
	}

	@IsTest
	private static void shouldClearFailures() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		MockDml.shouldSucceed();
		Test.stopTest();

		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdate(leads, false);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Failures were not cleared: ' + result?.getErrors());
		}
	}

	@IsTest
	private static void shouldGetAllRecordsFromHistory() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		DatabaseLayer.Dml.doInsert(accounts);

		Test.startTest();
		Map<SObjectType, List<SObject>> results = MockDml.INSERTED?.getAll();
		Test.stopTest();

		List<Account> insertedAccounts = results?.get(Account.SObjectType);
		Assert.areEqual(accounts?.size(), insertedAccounts?.size(), 'Wrong # of Accounts inserted');
	}

	@IsTest
	private static void shouldGetSpecificRecordFromHistory() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		Account firstAccount = accounts?.get(0);

		Test.startTest();
		DatabaseLayer.Dml.doInsert(accounts);
		Test.stopTest();

		Boolean wasInserted = MockDml.INSERTED?.wasProcessed(firstAccount);
		Boolean wasUpdated = MockDml.UPDATED?.wasProcessed(firstAccount);
		Assert.isTrue(wasInserted, 'Account was not inserted');
		Assert.isFalse(wasUpdated, 'Account should not have updated');
		Account insertedAccount = (Account) MockDml.INSERTED?.get(firstAccount);
		Assert.areEqual(firstAccount?.Id, insertedAccount?.Id, 'Wrong Account retrieved');
	}

	@IsTest
	private static void shouldCreateSnapshotOfMockDatabase() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		DatabaseLayer.Dml.doInsert(accounts);

		Test.startTest();
		MockDml.Database snapshot = MockDml.MockDatabase?.snapshot();
		Test.stopTest();

		// DML after the snapshot shows whether it is a copy
		DatabaseLayer.Dml.doDelete(accounts);
		Assert.isFalse(MockDml.INSERTED?.getAll()?.isEmpty(), 'MockDatabase: Should have inserted records');
		Assert.isFalse(snapshot?.inserted?.getAll()?.isEmpty(), 'Snapshot: Should have inserted records');
		Assert.isFalse(MockDml.DELETED?.getAll()?.isEmpty(), 'MockDatabase: Should have deleted records');
		Assert.isTrue(snapshot?.deleted?.getAll()?.isEmpty(), 'Snapshot: Should not have deleted records');
	}

	@IsTest
	private static void shouldNotMockAReleasePastTheStatementLimit() {
		Test.startTest();
		// A savepoint set before Test.startTest() doesn't exist after it
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());
		try {
			DatabaseLayer.Dml.releaseSavepoint(savepoint);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();

		MockDml.Savepoint savepointInfo = MockDml.SAVEPOINTS?.getAll()?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Released the mock savepoint');
	}

	@IsTest
	private static void shouldRecordAStatementPerSavepointOperation() {
		MockDatabase.Limits.simulate();

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Dml.releaseSavepoint(savepoint);
		Test.stopTest();

		Integer statements = DatabaseLayer.Limits.DML_STATEMENTS.getUsage();
		Assert.areEqual(3, statements, 'Wrong # of DML statements');
	}

	@IsTest
	private static void shouldHandleSetSavepoints() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		Test.stopTest();

		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS?.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Should not have been released');
		Assert.isFalse(savepointInfo?.wasRolledBack, 'Should not have been rolled back');
	}

	@IsTest
	private static void shouldHandleReleasedSavepoints() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.releaseSavepoint(savepoint);
		Test.stopTest();

		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS?.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isTrue(savepointInfo?.wasReleased, 'Was not released');
		Assert.isFalse(savepointInfo?.wasRolledBack, 'Should not have been rolled back');
	}

	@IsTest
	private static void shouldHandleRolledBackSavepoints() {
		MockDml.MockDatabase.resetOnRollback = true;
		Account account = new Account();

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDml.INSERTED?.getAll()?.isEmpty(), 'Did not roll back DML operation');
		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS?.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Should not have been released');
		Assert.isTrue(savepointInfo?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldTurnResetOnRollbackBackOnWhenErasingAllHistories() {
		MockDml.MockDatabase.resetOnRollback = false;

		Test.startTest();
		MockDml.eraseAllHistories();
		Test.stopTest();

		Assert.isTrue(MockDml.MockDatabase?.resetOnRollback, 'Did not turn resetOnRollback back on');
	}

	@IsTest
	private static void shouldRollBackToTheSameSavepointTwice() {
		Account firstAccount = new Account(Name = 'First');
		Account secondAccount = new Account(Name = 'Second');

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(firstAccount);
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Dml.doInsert(secondAccount);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDml.INSERTED?.getAll()?.isEmpty(), 'Kept DML from between the rollbacks');
	}

	@IsTest
	private static void shouldHandleRolledBackSavepointsWithoutResettingMockDatabase() {
		MockDml.MockDatabase.resetOnRollback = false;
		Account account = new Account();

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isFalse(MockDml.INSERTED?.getAll()?.isEmpty(), 'Savepoint should not have reset DML history');
		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS?.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Should not have been released');
		Assert.isTrue(savepointInfo?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldGetASpecificSavepoint() {
		System.Savepoint firstSavepoint = DatabaseLayer.Dml.setSavepoint();
		System.Savepoint secondSavepoint = DatabaseLayer.Dml.setSavepoint();
		// Roll back the second savepoint, to distinguish the two
		DatabaseLayer.Dml.rollback(secondSavepoint);

		Test.startTest();
		MockDml.Savepoint firstInfo = MockDml.SAVEPOINTS?.get(firstSavepoint);
		MockDml.Savepoint secondInfo = MockDml.SAVEPOINTS?.get(secondSavepoint);
		Test.stopTest();

		Assert.isNotNull(firstInfo, 'Did not return a Savepoint');
		Assert.isFalse(firstInfo?.wasRolledBack, 'Should not have been rolled back');
		Assert.isNotNull(secondInfo, 'Did not return a Savepoint');
		Assert.isTrue(secondInfo?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldGetASpecificSavepointByIndex() {
		System.Savepoint firstSavepoint = DatabaseLayer.Dml.setSavepoint();
		System.Savepoint secondSavepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.rollback(secondSavepoint);
		Integer firstIndex = MockDml.SAVEPOINTS?.get(firstSavepoint)?.index;
		Integer secondIndex = MockDml.SAVEPOINTS?.get(secondSavepoint)?.index;

		Test.startTest();
		MockDml.Savepoint firstByIndex = MockDml.SAVEPOINTS?.get(firstIndex);
		MockDml.Savepoint secondByIndex = MockDml.SAVEPOINTS?.get(secondIndex);
		Test.stopTest();

		Assert.isNotNull(firstByIndex, 'No Savepoint matching ' + firstIndex);
		Assert.isFalse(firstByIndex?.wasRolledBack, 'Should not have been rolled back');
		Assert.isNotNull(secondByIndex, 'No Savepoint matching ' + secondIndex);
		Assert.isTrue(secondByIndex?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldRunPreAndPostProcessorPluginLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(1, 0, 1);
	}

	@IsTest
	private static void shouldRunPluginErrorLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		MockDml.shouldFail();

		Test.startTest();
		try {
			// Updates will fail, since there isn't an Id set:
			DatabaseLayer.Dml.doUpdate(accounts);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException expected) {
			// As expected...
		}
		Test.stopTest();

		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(1, 1, 0);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfInvalidApexClassDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('An obviously invalid apex class name');
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoValueDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(null);
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoSettingsDefined() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.Plugins.init();
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	// **** HELPER **** //
	/**
	 * @description Checks that a conversion linked to the account its request named, and created the other records
	 * @param leadToConvert The lead conversion passed to the convert
	 * @param result The conversion's result
	 */
	private static void assertConvertedWithExistingAccount(
		Database.LeadConvert leadToConvert,
		Database.LeadConvertResult result
	) {
		Assert.areEqual(leadToConvert?.getLeadId(), result?.getLeadId(), 'Wrong LeadId');
		Assert.areEqual(leadToConvert?.getAccountId(), result?.getAccountId(), 'Did not use existing AccountId');
		Assert.areNotEqual(null, result?.getContactId(), 'Missing ConvertedContactId');
		Assert.areNotEqual(null, result?.getOpportunityId(), 'Missing ConvertedOpportunityId');
	}

	/**
	 * @description Checks that a conversion created its account, contact and opportunity, and set the lead's fields
	 * @param result The conversion's result
	 * @param convertedStatus The converted status the conversion requested
	 */
	private static void assertConvertedWithNewRecords(Database.LeadConvertResult result, String convertedStatus) {
		Id leadId = result?.getLeadId();
		Lead lead = (Lead) MockDml.CONVERTED?.get(leadId);
		Assert.areNotEqual(null, lead, 'Missing lead: ' + leadId);
		Assert.areNotEqual(null, lead?.ConvertedAccountId, 'Lead: Missing ConvertedAccountId');
		Assert.areNotEqual(null, lead?.ConvertedContactId, 'Lead: Missing ConvertedContactId');
		Assert.areNotEqual(null, lead?.ConvertedOpportunityId, 'Lead: Missing ConvertedOpportunityId');
		Assert.areEqual(true, lead?.IsConverted, 'Lead: Wrong IsConverted value');
		Assert.areEqual(convertedStatus, lead?.Status, 'Lead: Wrong Status value');
		Assert.areEqual(lead?.ConvertedAccountId, result?.getAccountId(), 'Result: Wrong AccountId');
		Assert.areEqual(lead?.ConvertedContactId, result?.getContactId(), 'Result: Wrong ContactId');
		Assert.areEqual(lead?.ConvertedOpportunityId, result?.getOpportunityId(), 'Result: Wrong OpportunityId');
	}

	/**
	 * @description Checks the results of a mocked delete that should have succeeded for every record
	 * @param records The records passed to the delete
	 * @param results The results the delete returned
	 */
	private static void assertDeletesSucceeded(List<SObject> records, List<Database.DeleteResult> results) {
		Assert.areEqual(records?.size(), results?.size(), 'Wrong # of results');
		for (Database.DeleteResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed');
		}
	}

	/**
	 * @description Checks that a mocked conversion succeeded for every lead, and MockDml registered each one
	 * @param leadsToConvert The lead conversions passed to the convert
	 * @param results The results the convert returned
	 */
	private static void assertLeadsConverted(
		List<Database.LeadConvert> leadsToConvert,
		List<Database.LeadConvertResult> results
	) {
		Assert.areEqual(leadsToConvert?.size(), results?.size(), 'Wrong # of results');
		List<SObject> convertedLeads = MockDml.CONVERTED?.getRecords(Lead.SObjectType);
		Assert.areEqual(results?.size(), convertedLeads?.size(), 'Wrong # of converted records');
		for (Database.LeadConvertResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
		}
	}

	/**
	 * @description Checks the results of a mocked insert or update that should have succeeded for every record
	 * @param records The records passed to the DML
	 * @param results The results the DML returned
	 */
	private static void assertSavesSucceeded(List<SObject> records, List<Database.SaveResult> results) {
		Assert.areEqual(records?.size(), results?.size(), 'Wrong # of results');
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	/**
	 * @description Builds a lead conversion for a lead
	 * @param leadId The lead's Id, or null to build a conversion that is missing one
	 * @param convertedStatus The converted status, or null to build a conversion that is missing one
	 * @return The lead conversion
	 */
	private static Database.LeadConvert initLeadConvert(Id leadId, String convertedStatus) {
		Database.LeadConvert leadToConvert = new Database.LeadConvert();
		leadToConvert?.setLeadId(leadId);
		leadToConvert?.setConvertedStatus(convertedStatus);
		return leadToConvert;
	}

	/**
	 * @description Builds a lead conversion for a new mock lead Id
	 * @param convertedStatus The converted status, or null to build a conversion that is missing one
	 * @return The lead conversion
	 */
	private static Database.LeadConvert initLeadConvert(String convertedStatus) {
		Id leadId = MockRecord.initRecordId(Lead.SObjectType);
		return MockDmlTest.initLeadConvert(leadId, convertedStatus);
	}

	/**
	 * @description Builds a lead conversion for each of a number of new mock leads
	 * @param numLeads The number of leads to convert
	 * @param convertedStatus The converted status, or null to build conversions that are missing one
	 * @return The lead conversions
	 */
	private static List<Database.LeadConvert> initLeadConverts(Integer numLeads, String convertedStatus) {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>{};
		for (Integer index = 0; index < numLeads; index++) {
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(convertedStatus);
			leadsToConvert?.add(leadToConvert);
		}
		return leadsToConvert;
	}

	/**
	 * @description Builds a record that MockDml can process without querying
	 * @param objectType The type of record to build
	 * @param withId Whether to give the record a mock Id, as an update or delete needs
	 * @return The record
	 */
	private static SObject initRecord(SObjectType objectType, Boolean withId) {
		MockRecord mockRecord = new MockRecord(objectType);
		if (withId == true) {
			mockRecord?.withId();
		}
		return mockRecord?.toSObject();
	}

	/**
	 * @description Builds TEST_SIZE records that MockDml can process without querying
	 * @param objectType The type of record to build
	 * @param withId Whether to give each record a mock Id, as an update or delete needs
	 * @return The records
	 */
	private static List<SObject> initRecords(SObjectType objectType, Boolean withId) {
		List<SObject> records = new List<SObject>{};
		for (Integer index = 0; index < TEST_SIZE; index++) {
			SObject record = MockDmlTest.initRecord(objectType, withId);
			records?.add(record);
		}
		return records;
	}

	/**
	 * @description Builds TEST_SIZE new records, without Ids, as an insert needs
	 * @param objectType The type of record to build
	 * @return The records
	 */
	private static List<SObject> initRecords(SObjectType objectType) {
		return MockDmlTest.initRecords(objectType, false);
	}

	/**
	 * @description Builds 3 new accounts, and makes MockDml fail only the 2nd one
	 * @return The accounts, in order: Good1, Bad, Good2
	 */
	private static List<Account> initAccountsWithOneBad() {
		MockDml.ConditionalFailure failure = new MockDmlTest.FailureByFieldValue('Name', 'Bad');
		MockDml.shouldFailIf(failure);
		Account firstGoodAccount = new Account(Name = 'Good1');
		Account badAccount = new Account(Name = 'Bad');
		Account secondGoodAccount = new Account(Name = 'Good2');
		return new List<Account>{ firstGoodAccount, badAccount, secondGoodAccount };
	}

	/** @description Fails one operation on one object, to show how a ConditionalFailure targets some DML */
	public class ExampleFailure implements MockDml.ConditionalFailure {
		/** @description The operation that fails */
		private Dml.Operation failingOperation;
		/** @description The object whose records fail */
		private SObjectType failingSObjectType;

		/**
		 * @description Constructor that configures which operation and SObject type should trigger a failure
		 * @param operation The DML operation that should trigger a failure
		 * @param objectType The SObject type that should trigger a failure
		 */
		public ExampleFailure(Dml.Operation operation, SObjectType objectType) {
			this.failingOperation = operation;
			this.failingSObjectType = objectType;
		}

		/**
		 * @description Checks if the given operation and record should trigger a failure exception
		 * @param operation The DML operation being performed
		 * @param record The SObject record being operated on
		 * @return Exception to throw if conditions match, null otherwise
		 */
		public Exception checkFailure(Dml.Operation operation, SObject record) {
			Boolean shouldFail =
				operation == this.failingOperation &&
				record?.getSObjectType() == this.failingSObjectType;
			return (shouldFail) ? new System.DmlException() : null;
		}
	}

	/** @description Fails only records whose field matches a value, to fail some records of a request but not others */
	private class FailureByFieldValue implements MockDml.ConditionalFailure {
		/** @description The API name of the field to check */
		private String fieldName;
		/** @description The field value that fails a record */
		private Object failingValue;

		/**
		 * @description Constructor that configures which field value should trigger a failure
		 * @param fieldName The API name of the field to check, ex: Name
		 * @param failingValue The field value that should trigger a failure
		 */
		private FailureByFieldValue(String fieldName, Object failingValue) {
			this.fieldName = fieldName;
			this.failingValue = failingValue;
		}

		/**
		 * @description Checks if the record's field matches the failing value
		 * @param operation The DML operation being performed
		 * @param record The SObject record being operated on
		 * @return Exception to throw if the field matches, null otherwise
		 */
		public Exception checkFailure(Dml.Operation operation, SObject record) {
			Boolean shouldFail = record?.get(this.fieldName) == this.failingValue;
			return shouldFail ? new System.DmlException() : null;
		}
	}
}
