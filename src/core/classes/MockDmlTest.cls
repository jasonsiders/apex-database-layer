@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs,PMD.CyclomaticComplexity,PMD.NcssCount')
@IsTest
private class MockDmlTest {
	// **** VARIABLES **** //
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
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, convertedStatus);
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml?.doConvert(leadsToConvert);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leadsToConvert?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			results?.size(),
			MockDml.CONVERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of converted records'
		);
		for (Database.LeadConvertResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Id leadId = result?.getLeadId();
			Lead lead = (Lead) MockDml.CONVERTED.get(leadId);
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
	}

	@IsTest
	private static void shouldMockConvertWithNoOpportunity() {
		Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
		Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, 'Foo');
		leadToConvert?.setDoNotCreateOpportunity(true);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert);
		Test.stopTest();

		Assert.isTrue(result?.isSuccess(), 'Did not succeed');
		Assert.isNull(result?.getOpportunityId(), 'Should not have a ConvertedOpportunityId');
	}

	@IsTest
	private static void shouldMockLeadConvertWithExistingRecords() {
		Account account = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();
		Map<Id, Lead> leads = new Map<Id, Lead>();
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			leads?.put(lead?.Id, lead);
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, 'Foo!');
			leadToConvert?.setAccountId(account?.Id);
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml?.doConvert(leadsToConvert);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leadsToConvert?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			results?.size(),
			MockDml.CONVERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of converted records'
		);
		for (Database.LeadConvertResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Id leadId = result?.getLeadId();
			Lead lead = leads?.get(leadId);
			Assert.areNotEqual(null, lead, 'No lead w/matching Id: ' + leadId);
			Assert.areEqual(account?.Id, result?.getAccountId(), 'Did not use existing AccountId');
			Assert.areNotEqual(null, result?.getContactId(), 'Missing ConvertedContactId');
			Assert.areNotEqual(null, result?.getOpportunityId(), 'Missing ConvertedOpportunityId');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfMissingLeadIdOnConvert() {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			// ! Missing lead id -- will cause an error
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(null, 'Foo!');
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('An error was not thrown for missing Lead Id');
		} catch (System.DmlException error) {
			// As expected...
		} finally {
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowExceptionIfMissingLeadStatusConvert() {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			// ! Missing converted status -- will cause an error
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, null);
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('An error was not thrown for missing converted status');
		} catch (System.DmlException error) {
			// As expected...
		} finally {
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorInjectedOnConvert() {
		MockDml.shouldFail();
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, 'Some Status');
			leadsToConvert?.add(leadToConvert);
		}

		Test.startTest();
		try {
			DatabaseLayer.Dml?.doConvert(leadsToConvert);
			Assert.fail('Did not throw an error');
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.CONVERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of converted records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldUndoEarlierConversionsIfALaterLeadFailsWithAllOrNone() {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < 3; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, 'Some Status');
			leadsToConvert?.add(leadToConvert);
		}
		Id failingLeadId = leadsToConvert?.get(1)?.getLeadId();
		MockDml.shouldFailIf(new MockDmlTest.FailureByFieldValue('Id', failingLeadId));

		Test.startTest();
		try {
			DatabaseLayer.Dml.doConvert(leadsToConvert);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException error) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(0, MockDml.CONVERTED?.getRecords(Lead.SObjectType)?.size(), 'Kept converted leads');
		Assert.areEqual(0, MockDml.INSERTED?.getRecords(Account.SObjectType)?.size(), 'Kept created accounts');
		Assert.areEqual(0, MockDml.INSERTED?.getRecords(Contact.SObjectType)?.size(), 'Kept created contacts');
		Assert.areEqual(0, MockDml.INSERTED?.getRecords(Opportunity.SObjectType)?.size(), 'Kept created opportunities');
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnConvert() {
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
			Database.LeadConvert leadToConvert = MockDmlTest.initLeadConvert(lead?.Id, 'Some Status');
			leadsToConvert?.add(leadToConvert);
		}
		MockDml.shouldFail();

		Test.startTest();
		List<Database.LeadConvertResult> results = DatabaseLayer.Dml.doConvert(leadsToConvert, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leadsToConvert?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.CONVERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of converted records');
		for (Database.LeadConvertResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
		}
	}

	@IsTest
	private static void shouldMockDelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDelete(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.DELETED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of deleted records'
		);
		for (Database.DeleteResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Should not have succeeded');
		}
	}

	@IsTest
	private static void shouldMockDeleteAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDeleteAsync(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.DELETED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of deleted records'
		);
		for (Database.DeleteResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Should not have succeeded');
		}
	}

	@IsTest
	private static void shouldMockDeleteImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml?.doDeleteImmediate(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.DELETED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of deleted records'
		);
		for (Database.DeleteResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Should not have succeeded');
		}
	}

	@IsTest
	private static void shouldMockEmptyRecycleBin() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		DatabaseLayer.Dml?.doDelete(leads);

		Test.startTest();
		List<Database.EmptyRecycleBinResult> results = DatabaseLayer.Dml?.emptyRecycleBin(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(results?.size(), MockDml.PURGED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # purged');
		for (Database.EmptyRecycleBinResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Should not have succeeded');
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
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.DELETED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of deleted records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnDelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.DeleteResult> results = DatabaseLayer.Dml.doDelete(leads, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.DELETED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of deleted records');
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
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.INSERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of inserted records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockInsertAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doInsertAsync(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.INSERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of inserted records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockInsertImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doInsertImmediate(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.INSERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of inserted records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnInsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.INSERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of inserted records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnInsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doInsert(leads, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.INSERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of inserted records');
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
		} catch (System.DmlException error) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(0, MockDml.INSERTED?.getRecords(Account.SObjectType)?.size(), 'Registered records');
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
		Assert.areEqual(2, MockDml.INSERTED?.getRecords(Account.SObjectType)?.size(), 'Wrong # of inserted records');
		Assert.isTrue(MockDml.INSERTED?.wasProcessed(accounts?.get(0)), 'Did not register the first record');
		Assert.isTrue(MockDml.INSERTED?.wasProcessed(accounts?.get(2)), 'Did not register the third record');
		Assert.isNull(accounts?.get(1)?.Id, 'Assigned an Id to the failed record');
	}

	@IsTest
	private static void shouldFailInsertOfRecordWithId() {
		Account account = (Account) new MockRecord(Account.SObjectType)?.withId()?.toSObject();

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(account);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException error) {
			String message = error?.getMessage();
			Boolean isExpectedError = message?.contains('cannot specify Id in an insert call');
			Assert.isTrue(isExpectedError, 'Wrong error: ' + message);
		}
		Test.stopTest();

		Assert.isFalse(MockDml.INSERTED?.wasProcessed(account), 'Registered the record');
	}

	@IsTest
	private static void shouldMockPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doPublish(events);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(events?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			events?.size(),
			MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType)?.size(),
			'Wrong # of published records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		DatabaseLayer.Dml.doPublish(events);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(
			0,
			MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType)?.size(),
			'Wrong # of published records'
		);
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorOnPublish() {
		List<BatchApexErrorEvent> events = MockDmlTest.initRecords(BatchApexErrorEvent.SObjectType);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doPublish(events);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(events?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			0,
			MockDml.PUBLISHED?.getRecords(BatchApexErrorEvent.SObjectType)?.size(),
			'Wrong # of published records'
		);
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
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.UNDELETED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of undeleted records'
		);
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
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.UNDELETED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of undeleted records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUndelete() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		List<Database.UndeleteResult> results = DatabaseLayer.Dml.doUndelete(leads, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.UNDELETED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of undeleted records');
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
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.UPDATED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of updated records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockUpdateAsync() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdateAsync(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.UPDATED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of updated records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldMockUpdateImmediate() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdateImmediate(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.UPDATED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of updated records'
		);
		for (Database.SaveResult result : results) {
			Assert.isTrue(result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfErrorOnUpdate() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdate(leads);
			Assert.fail('Did not throw an error');
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.UPDATED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of updated records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUpdate() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doUpdate(leads, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.UPDATED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of updated records');
		for (Database.SaveResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldThrowExceptionIfUpdatingRecordWithoutId() {
		Account accountWithoutId = new Account(Name = 'No Id');

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdate(accountWithoutId);
			Assert.fail('Did not throw a System.DmlException');
		} catch (System.DmlException error) {
			String message = error?.getMessage();
			Boolean isExpectedError = message?.contains('Id not specified in an update call');
			Assert.isTrue(isExpectedError, 'Wrong error: ' + message);
		}
		Test.stopTest();

		Assert.isNull(accountWithoutId?.Id, 'Assigned an Id');
		Assert.areEqual(0, MockDml.UPDATED?.getRecords(Account.SObjectType)?.size(), 'Registered the record');
	}

	@IsTest
	private static void shouldFailSilentlyIfUpdatingRecordWithoutIdAndNotAllOrNone() {
		List<Account> accounts = new List<Account>{ new Account(Name = 'No Id') };

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(accounts, false)?.get(0);
		Test.stopTest();

		Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
		String message = result?.getErrors()?.get(0)?.getMessage();
		Assert.areEqual('Id not specified in an update call', message, 'Wrong error');
		Assert.areEqual(0, MockDml.UPDATED?.getRecords(Account.SObjectType)?.size(), 'Registered the record');
	}

	@IsTest
	private static void shouldMockUpsert() {
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.UpsertResult> results = DatabaseLayer.Dml?.doUpsert(leads);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(
			leads?.size(),
			MockDml.UPSERTED?.getRecords(Lead.SObjectType)?.size(),
			'Wrong # of upserted records'
		);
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
		} catch (Exception error) {
			// ...as expected...
			Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
			Assert.areEqual(0, MockDml.UPSERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of upserted records');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldFailSilentlyIfErrorAndNotAllOrNoneOnUpsert() {
		MockDml.shouldFail();
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);

		Test.startTest();
		List<Database.UpsertResult> results = DatabaseLayer.Dml.doUpsert(leads, false);
		Assert.areEqual(0, Limits.getDmlStatements(), 'Performed actual DML');
		Test.stopTest();

		Assert.areEqual(leads?.size(), results?.size(), 'Wrong # of results');
		Assert.areEqual(0, MockDml.UPSERTED?.getRecords(Lead.SObjectType)?.size(), 'Wrong # of upserted records');
		for (Database.UpsertResult result : results) {
			Assert.isFalse(result?.isSuccess(), 'Should not have succeeded');
			Assert.areNotEqual(null, result?.getId(), 'Missing Id');
		}
	}

	@IsTest
	private static void shouldProvideUsefulInformationAboutProcessedRecords() {
		Lead testLead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
		// Pre-test asserts
		Assert.isFalse(MockDml.UPDATED.wasProcessed(testLead), 'Pre-test: Should not have been processed');
		Assert.areEqual(null, MockDml.UPDATED.get(testLead), 'Pre-test: Lead was processed');
		Assert.areEqual(0, MockDml.UPDATED.getRecords(Lead.SObjectType)?.size(), 'Pre-test: Wrong # of lead updates');
		Assert.areEqual(0, MockDml.UPDATED.getRecords(Lead.SObjectType)?.size(), 'Pre-test: Wrong # of total updates');
		testLead.Company = 'Credicor Inc.';

		Test.startTest();
		DatabaseLayer.Dml?.doUpdate(testLead);
		Test.stopTest();

		// Post-test asserts
		Assert.isTrue(MockDml.UPDATED.wasProcessed(testLead), 'Lead was not processed');
		Lead updatedLead = (Lead) MockDml.UPDATED.get(testLead);
		Assert.areNotEqual(null, updatedLead, 'Lead was not updated');
		Assert.areEqual(testLead?.Company, updatedLead?.Company, 'Did not update Company');
		Assert.areEqual(1, MockDml.UPDATED.getRecords(Lead.SObjectType)?.size(), 'Wrong # of lead updates');
		Assert.areEqual(1, MockDml.UPDATED.getRecords(Lead.SObjectType)?.size(), 'Wrong # of total updates');

		// Callers can also call this method to erase the current history:
		MockDml.eraseAllHistories();
		Assert.isTrue(MockDml.UPDATED.getAll()?.isEmpty(), 'Did not reset history');
	}

	@IsTest
	private static void shouldInjectCustomFailureLogic() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		MockDml.ConditionalFailure failure = new MockDmlTest.ExampleFailure(
			Dml.Operation.DO_UPDATE,
			Account.SObjectType
		);
		MockDml.shouldFailIf(failure);

		Test.startTest();
		// Inserts should succeed
		try {
			DatabaseLayer.Dml.doInsert(accounts);
		} catch (System.DmlException error) {
			Assert.fail('An error was thrown');
		}
		// Updates should throw an error
		try {
			DatabaseLayer.Dml.doUpdate(accounts);
			Assert.fail('Did not throw an error');
		} catch (System.DmlException error) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldClearFailures() {
		// The MockDml class provides a way to clear failures from an object
		List<Lead> leads = MockDmlTest.initRecords(Lead.SObjectType, true);
		MockDml.shouldFail();

		Test.startTest();
		// Since the DML object has a failure, it will throw an error when run:
		try {
			DatabaseLayer.Dml?.doUpdate(leads);
			Assert.fail('Did not throw an error');
		} catch (System.DmlException error) {
			// As expected...
		}

		// Now clear the failure and try again - an error should NOT be thrown
		MockDml.shouldSucceed();
		try {
			DatabaseLayer.Dml?.doUpdate(leads);
		} catch (System.DmlException error) {
			Assert.fail('An error was thrown; failures were not cleared');
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldGetAllRecordsFromHistory() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		DatabaseLayer.Dml.doInsert(accounts);

		Test.startTest();
		Map<SObjectType, List<SObject>> results = MockDml.INSERTED.getAll();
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

		Assert.isTrue(MockDml.INSERTED?.wasProcessed(firstAccount), 'Account was not inserted');
		Assert.isFalse(MockDml.UPDATED?.wasProcessed(firstAccount), 'Account should not have updated');
		Account insertedAccount = (Account) MockDml.INSERTED?.get(firstAccount);
		Assert.areEqual(firstAccount?.Id, insertedAccount?.Id, 'Wrong Account retrieved');
	}

	@IsTest
	private static void shouldCreateSnapshotOfMockDatabase() {
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);
		DatabaseLayer.Dml.doInsert(accounts);

		Test.startTest();
		// Take a snapshot
		MockDml.Database snapshot = MockDml.MockDatabase?.snapshot();
		Test.stopTest();

		// Now simulate deleting the records:
		DatabaseLayer.Dml.doDelete(accounts);
		// Both the current MockDatabase & the snapshot should be aware Inserted records:
		Assert.isFalse(MockDml.INSERTED?.getAll()?.isEmpty(), 'MockDatabase: Should have inserted records');
		Assert.isFalse(snapshot?.inserted?.getAll()?.isEmpty(), 'Snapshot: Should have inserted records');
		// Only the MockDatabase is aware of the deleted records:
		Assert.isFalse(MockDml.DELETED?.getAll()?.isEmpty(), 'MockDatabase: Should have deleted records');
		Assert.isTrue(snapshot?.deleted?.getAll()?.isEmpty(), 'Snapshot: Should not have deleted records');
	}

	@IsTest
	private static void shouldNotMockAReleasePastTheStatementLimit() {
		Test.startTest();
		// A savepoint set before Test.startTest() doesn't exist after it
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayerTestUtils.FakeLimits fake = DatabaseLayerTestUtils.useFakeLimits();
		fake.dmlStatements = Limits.getLimitDmlStatements();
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
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isTrue(savepointInfo?.wasReleased, 'Was not released');
		Assert.isFalse(savepointInfo?.wasRolledBack, 'Should not have been rolled back');
	}

	@IsTest
	private static void shouldHandleRolledBackSavepoints() {
		MockDml.MockDatabase.resetOnRollback = true;

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(new Account());
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDml.INSERTED.getAll()?.isEmpty(), 'Did not roll back DML operation');
		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Should not have been released');
		Assert.isTrue(savepointInfo?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldRollBackToTheSameSavepointTwice() {
		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(new Account(Name = 'First'));
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Dml.doInsert(new Account(Name = 'Second'));
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isTrue(MockDml.INSERTED.getAll()?.isEmpty(), 'Kept DML from between the rollbacks');
	}

	@IsTest
	private static void shouldHandleRolledBackSavepointsWithoutResettingMockDatabase() {
		MockDml.MockDatabase.resetOnRollback = false;

		Test.startTest();
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(new Account());
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		Assert.isFalse(MockDml.INSERTED.getAll()?.isEmpty(), 'Savepoint should not have reset DML history');
		Assert.isNotNull(savepoint, 'Did not return a System.Savepoint');
		List<MockDml.Savepoint> savepointInfos = MockDml.SAVEPOINTS.getAll();
		Assert.areEqual(1, savepointInfos?.size(), 'Wrong # of Savepoints');
		MockDml.Savepoint savepointInfo = savepointInfos?.get(0);
		Assert.isFalse(savepointInfo?.wasReleased, 'Should not have been released');
		Assert.isTrue(savepointInfo?.wasRolledBack, 'Was not rolled back');
	}

	@IsTest
	private static void shouldGetASpecificSavepoint() {
		System.Savepoint sp1 = DatabaseLayer.Dml.setSavepoint();
		System.Savepoint sp2 = DatabaseLayer.Dml.setSavepoint();
		// Roll back the second savepoint, to distinguish the two:
		DatabaseLayer.Dml.rollback(sp2);

		Test.startTest();
		MockDml.Savepoint spInfo1 = MockDml.SAVEPOINTS.get(sp1);
		MockDml.Savepoint spInfo2 = MockDml.SAVEPOINTS.get(sp2);
		Test.stopTest();

		// The first savepoint should not be rolled back:
		Assert.isNotNull(spInfo1, 'Did not return a Savepoint');
		Assert.isFalse(spInfo1?.wasRolledBack, 'Should not have been rolled back');
		Assert.isNotNull(MockDml.Savepoints.get(spInfo1?.index), 'No Savepoint matching ' + spInfo1?.index);
		// The second savepoint should be rolled back:
		Assert.isNotNull(spInfo2, 'Did not return a Savepoint');
		Assert.isTrue(spInfo2?.wasRolledBack, 'Was not rolled back');
		Assert.isNotNull(MockDml.Savepoints.get(spInfo2?.index), 'No Savepoint matching ' + spInfo2?.index);
	}

	@IsTest
	private static void shouldRunPreAndPostProcessorPluginLogic() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong number of pre-dml plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPostCalls, 'Wrong number of post-dml plugin calls');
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
		} catch (System.DmlException error) {
			// As expected...
		}
		Test.stopTest();

		Assert.areEqual(1, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong number of pre-dml plugin calls');
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPostCalls, 'Wrong number of post-dml plugin calls');
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfInvalidApexClassDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins('An obviously invalid apex class name');
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong number of pre-dml plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPostCalls, 'Wrong number of post-dml plugin calls');
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoValueDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(null);
		List<Account> accounts = MockDmlTest.initRecords(Account.SObjectType, false);

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(accounts)?.get(0);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong number of pre-dml plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPostCalls, 'Wrong number of post-dml plugin calls');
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
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPreCalls, 'Wrong number of pre-dml plugin calls');
		Assert.areEqual(
			0,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
		Assert.areEqual(0, DatabaseLayerTestUtils.DmlPluginSpy?.numPostCalls, 'Wrong number of post-dml plugin calls');
	}

	// **** HELPER **** //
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

	private static List<SObject> initRecords(SObjectType objectType, Boolean withId) {
		List<SObject> records = new List<SObject>();
		for (Integer i = 0; i < TEST_SIZE; i++) {
			MockRecord mock = new MockRecord(objectType);
			if (withId == true) {
				mock?.withId();
			}
			SObject record = mock?.toSObject();
			records?.add(record);
		}
		return records;
	}

	private static List<SObject> initRecords(SObjectType objectType) {
		return MockDmlTest.initRecords(objectType, false);
	}

	/**
	 * @description Builds 3 new accounts, and makes MockDml fail only the 2nd one
	 * @return The accounts, in order: Good1, Bad, Good2
	 */
	private static List<Account> initAccountsWithOneBad() {
		MockDml.shouldFailIf(new MockDmlTest.FailureByFieldValue('Name', 'Bad'));
		return new List<Account>{ new Account(Name = 'Good1'), new Account(Name = 'Bad'), new Account(Name = 'Good2') };
	}

	// **** INNER **** //
	/**
	 * @description Example implementation of ConditionalFailure interface for testing DML operation failures
	 */
	public class ExampleFailure implements MockDml.ConditionalFailure {
		private Dml.Operation failingOperation;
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
			// Only throw an error if updating an Account
			Boolean shouldFail =
				operation == this.failingOperation &&
				record?.getSObjectType() == this.failingSObjectType;
			return (shouldFail) ? new System.DmlException() : null;
		}
	}

	/**
	 * @description Fails only the records whose field matches a value, to fail some records of a request but not others
	 */
	private class FailureByFieldValue implements MockDml.ConditionalFailure {
		private String fieldName;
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
