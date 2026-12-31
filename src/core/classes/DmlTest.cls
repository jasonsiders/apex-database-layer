@IsTest
private class DmlTest {
	private static final LeadStatus CONVERTED_STATUS;

	static {
		CONVERTED_STATUS = DmlTest.getConvertedStatus();
		// Custom metadata actually defined in the org should not interfere with this test
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldDoInsert() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoInsertWithAccessLevel() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoInsertWithAllOrNone() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoInsertWithDmlOptions() {
		Account account = DmlTest.initAccount();
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, options);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldApplyDmlOptionsOnInsert() {
		String longName = 'x'.repeat(300);
		Account account = new Account(Name = longName);
		Database.DmlOptions options = new Database.DmlOptions();
		options.AllowFieldTruncation = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, options, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		Id accountId = result?.getId();
		Account saved = [SELECT Name FROM Account WHERE Id = :accountId];
		Assert.areEqual(255, saved?.Name?.length(), 'Name was not truncated');
	}

	@IsTest
	private static void shouldDoInsertWithAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoInsertWithDmlOptionsAndAccessLevel() {
		Account account = DmlTest.initAccount();
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account, options, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoInsertAsync() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertAsync(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoInsertAsyncWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertAsync(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoInsertAsyncWithCallback() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncSaveCallback callback = new Dml.EmptySaveCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertAsync(account, callback);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoInsertAsyncWithCallbackAndAccessLevel() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncSaveCallback callback = new Dml.EmptySaveCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertAsync(account, callback, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoInsertImmediate() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertImmediate(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoInsertImmediateWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertImmediate(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdate() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpdateWithAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpdateWithAllOrNone() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpdateWithDmlOptions() {
		Account account = DmlTest.initAccount();
		insert account;
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, options);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldApplyDmlOptionsOnUpdate() {
		Account account = DmlTest.initAccount();
		insert account;
		account.Name = 'x'.repeat(300);
		Database.DmlOptions options = new Database.DmlOptions();
		options.AllowFieldTruncation = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, options, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		Account saved = [SELECT Name FROM Account WHERE Id = :account.Id];
		Assert.areEqual(255, saved?.Name?.length(), 'Name was not truncated');
	}

	@IsTest
	private static void shouldDoUpdateWithAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpdateWithDmlOptionsAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doUpdate(account, options, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpdateAsync() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateAsync(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdateAsyncWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateAsync(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdateAsyncWithCallback() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncSaveCallback callback = new Dml.EmptySaveCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateAsync(account, callback);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdateAsyncWithCallbackAndAccessLevel() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncSaveCallback callback = new Dml.EmptySaveCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateAsync(account, callback, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdateImmediate() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateImmediate(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpdateImmediateWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doUpdateImmediate(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoUpsert() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithAccessLevel() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(account, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithAllOrNone() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(account, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithExternalIdField() {
		Account toUpsert = DmlTest.initAccount();
		SObjectField externalIdField = Account.Id;

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml?.doUpsert(toUpsert, externalIdField);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(account, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithExternalIdFieldAndAccessLevel() {
		Account toUpsert = DmlTest.initAccount();
		SObjectField externalIdField = Account.Id;

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(
			toUpsert,
			externalIdField,
			System.AccessLevel.SYSTEM_MODE
		);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithExternalIdFieldAndAllOrNone() {
		Account toUpsert = DmlTest.initAccount();
		SObjectField externalIdField = Account.Id;

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(toUpsert, externalIdField, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUpsertWithExternalIdFieldAndAllOrNoneAndAccessLevel() {
		Account toUpsert = DmlTest.initAccount();
		SObjectField externalIdField = Account.Id;

		Test.startTest();
		Database.UpsertResult result = DatabaseLayer.Dml.doUpsert(
			toUpsert,
			externalIdField,
			true,
			System.AccessLevel.SYSTEM_MODE
		);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDelete() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithAllOrNone() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithId() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account?.Id);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithIdAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account?.Id, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithIdAndAllOrNone() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account?.Id, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteWithIdAndAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;

		Test.startTest();
		Database.DeleteResult result = DatabaseLayer.Dml.doDelete(account?.Id, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoDeleteAsync() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteAsync(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoDeleteAsyncWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteAsync(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoDeleteAsyncWithCallback() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncDeleteCallback callback = new Dml.EmptyDeleteCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteAsync(account, callback);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoDeleteAsyncWithCallbackAndAccessLevel() {
		Account account = DmlTest.initAccount();
		DataSource.AsyncDeleteCallback callback = new Dml.EmptyDeleteCallback();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteAsync(account, callback, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoDeleteImmediate() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteImmediate(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldDoDeleteImmediateWithAccessLevel() {
		Account account = DmlTest.initAccount();
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doDeleteImmediate(account, System.AccessLevel.SYSTEM_MODE);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldEmptyRecycleBin() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.EmptyRecycleBinResult result = DatabaseLayer.Dml.emptyRecycleBin(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldEmptyRecycleBinWithId() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.EmptyRecycleBinResult result = DatabaseLayer.Dml.emptyRecycleBin(account?.Id);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndelete() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithAllOrNone() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account, true, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithId() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account?.Id);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithIdAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account?.Id, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithIdAndAllOrNone() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(account?.Id, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoUndeleteWithIdAndAllOrNoneAndAccessLevel() {
		Account account = DmlTest.initAccount();
		insert account;
		delete account;

		Test.startTest();
		Database.UndeleteResult result = DatabaseLayer.Dml.doUndelete(
			account?.Id,
			true,
			System.AccessLevel.SYSTEM_MODE
		);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoPublish() {
		BatchApexErrorEvent event = new BatchApexErrorEvent();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doPublish(event);
		Test.stopTest();

		// Only the platform can fire BatchApexErrorEvent; newer API versions enforce this,
		// and this package has no platform events of its own to publish instead
		Assert.areEqual(false, result?.isSuccess(), 'Published a platform-only event');
	}

	@IsTest
	private static void shouldDoPublishWithAccessLevel() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		BatchApexErrorEvent event = new BatchApexErrorEvent();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doPublish(event, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		// The platform rejects BatchApexErrorEvent in either access mode
		Assert.areEqual(false, result?.isSuccess(), 'Published a platform-only event');
		Assert.areEqual(
			System.AccessLevel.SYSTEM_MODE,
			DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest?.accessLevel,
			'Wrong access level'
		);
	}

	@IsTest
	private static void shouldNameTheSObjectTypeOfMultipleRecords() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		List<Account> accounts = new List<Account>{ new Account(Name = 'Account 1'), new Account(Name = 'Account 2') };

		Test.startTest();
		DatabaseLayer.Dml.doInsert(accounts);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		String expectedType = Account.SObjectType.toString();
		Assert.areEqual(expectedType, request?.sObjectType, 'Wrong SObjectType');
	}

	@IsTest
	private static void shouldDoConvert() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoConvertWithAllOrNone() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert, true);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoConvertWithDmlOptions() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert, options);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoConvertWithAccessLevel() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(leadToConvert, System.AccessLevel.SYSTEM_MODE);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoConvertWithDmlOptionsAndAccessLevel() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);
		Database.DmlOptions options = new Database.DmlOptions();
		options.OptAllOrNone = true;

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(
			leadToConvert,
			options,
			System.AccessLevel.SYSTEM_MODE
		);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldDoConvertWithAllOrNoneAndAccessLevel() {
		Lead lead = DatabaseLayerTestUtils.initLead();
		insert lead;
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);

		Test.startTest();
		Database.LeadConvertResult result = DatabaseLayer.Dml.doConvert(
			leadToConvert,
			true,
			System.AccessLevel.SYSTEM_MODE
		);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'Did not succeed: ' + result?.getErrors());
	}

	@IsTest
	private static void shouldProcessEmptyDeleteCallback() {
		// Purely for code coverage: async DML needs an external object, and this package has none
		Dml.EmptyDeleteCallback callback = new Dml.EmptyDeleteCallback();

		Test.startTest();
		try {
			callback?.processDelete(null);
		} catch (Exception error) {
			Assert.fail('Failed to run the empty delete callback: ' + error);
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldProcessEmptySaveCallback() {
		// Purely for code coverage: async DML needs an external object, and this package has none
		Dml.EmptySaveCallback callback = new Dml.EmptySaveCallback();

		Test.startTest();
		try {
			callback?.processSave(null);
		} catch (Exception error) {
			Assert.fail('Failed to run the empty save callback: ' + error);
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldHandleSavepoints() {
		Account account = DmlTest.initAccount();

		Test.startTest();
		// A savepoint set before Test.startTest() doesn't exist after it
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		insert account;
		DatabaseLayer.Dml.rollback(savepoint);
		DatabaseLayer.Dml.releaseSavepoint(savepoint);
		Test.stopTest();

		Integer numAccounts = [SELECT COUNT() FROM Account];
		Assert.isNotNull(savepoint, 'Did not set a savepoint');
		Assert.areEqual(0, numAccounts, 'DML operation was not rolled back');
	}

	@IsTest
	private static void shouldBlockSetSavepointPastTheStatementLimit() {
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());

		Test.startTest();
		try {
			DatabaseLayer.Dml.setSavepoint();
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldRollbackPastTheStatementLimit() {
		// At the limit, the platform's uncatchable error aborts the transaction, and with it the work to undo
		Account account = DmlTest.initAccount();

		Test.startTest();
		// A savepoint set before Test.startTest() doesn't exist after it
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		DatabaseLayer.Dml.doInsert(account);
		// Reports the limit spent only now, since setSavepoint and doInsert check it
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());
		DatabaseLayer.Dml.rollback(savepoint);
		Test.stopTest();

		List<Account> accounts = [SELECT Id FROM Account WHERE Id = :account.Id];
		Assert.isTrue(accounts?.isEmpty(), 'Did not roll back the insert');
	}

	@IsTest
	private static void shouldBlockReleaseSavepointPastTheStatementLimit() {
		Test.startTest();
		// A savepoint set before Test.startTest() doesn't exist after it
		System.Savepoint savepoint = DatabaseLayer.Dml.setSavepoint();
		// Reports the limit spent only now, since setSavepoint checks it
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());
		try {
			DatabaseLayer.Dml.releaseSavepoint(savepoint);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	@IsTest
	private static void shouldBlockDmlPastTheStatementLimit() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		Account account = DmlTest.initAccount();
		Integer usage = Limits.getLimitDmlStatements();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, usage);
		String expectedMessage = 'Too many DML statements: ' + (usage + 1);
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(account);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expectedMessage, caught?.getMessage(), 'Wrong message');
		Assert.isNull(account?.Id, 'Inserted the record');
		Assert.areEqual(
			1,
			DatabaseLayerTestUtils.DmlPluginSpy?.numErrorCalls,
			'Wrong number of dml error plugin calls'
		);
	}

	@IsTest
	private static void shouldBlockDmlPastTheRowLimit() {
		Account firstAccount = DmlTest.initAccount();
		Account secondAccount = DmlTest.initAccount();
		List<Account> accounts = new List<Account>{ firstAccount, secondAccount };
		Integer usage = Limits.getLimitDmlRows() - 1;
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_ROWS, usage);
		String expectedMessage = 'Too many DML rows: ' + (usage + accounts?.size());
		Exception caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsert(accounts);
			Assert.fail('Did not throw a DatabaseLayer.LimitException');
		} catch (DatabaseLayer.LimitException error) {
			caught = error;
		}
		Test.stopTest();

		Assert.areEqual(expectedMessage, caught?.getMessage(), 'Wrong message');
		Assert.isNull(accounts?.get(0)?.Id, 'Inserted the records');
	}

	@IsTest
	private static void shouldNotRecordRealUsageWhileSimulating() {
		Account account = DmlTest.initAccount();
		MockDatabase.Limits.simulate();

		Test.startTest();
		DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Integer statements = DatabaseLayer.Limits.DML_STATEMENTS.getUsage();
		Integer rows = DatabaseLayer.Limits.DML_ROWS.getUsage();
		Assert.isNotNull(account?.Id, 'Did not insert the record');
		Assert.areEqual(0, statements, 'Recorded a real DML statement as simulated usage');
		Assert.areEqual(0, rows, 'Recorded real DML rows as simulated usage');
	}

	@IsTest
	private static void shouldAllowEmptyDmlPastTheStatementLimit() {
		// DML on an empty list spends no statement
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());

		Test.startTest();
		List<Database.SaveResult> results = DatabaseLayer.Dml.doInsert(new List<Account>{});
		Test.stopTest();

		Assert.isTrue(results?.isEmpty(), 'Wrong # of results');
	}

	@IsTest
	private static void shouldPublishPastTheStatementLimit() {
		// Publish-immediately events spend a separate budget, which Apex can't tell apart, so publish isn't checked
		BatchApexErrorEvent event = new BatchApexErrorEvent();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doPublish(event);
		Test.stopTest();

		Assert.isNotNull(result, 'Did not publish');
	}

	@IsTest
	private static void shouldNotCheckAsyncDmlAgainstTheStatementLimit() {
		// DML on external objects spends no DML statements or rows
		Account account = DmlTest.initAccount();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertAsync(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldNotCheckImmediateDmlAgainstTheStatementLimit() {
		// DML on external objects spends no DML statements or rows
		Account account = DmlTest.initAccount();
		MockDatabase.Limits.setUsage(DatabaseLayer.Limits.DML_STATEMENTS, Limits.getLimitDmlStatements());
		System.TypeException caught;

		Test.startTest();
		try {
			DatabaseLayer.Dml.doInsertImmediate(account);
			Assert.fail('Did not throw a System.TypeException');
		} catch (System.TypeException error) {
			caught = error;
		}
		Test.stopTest();

		DmlTest.assertInvalidEntityType(caught);
	}

	@IsTest
	private static void shouldRunPreAndPostProcessorPluginLogic() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(1, 0, 1);
	}

	@IsTest
	private static void shouldRunPluginErrorLogic() {
		String pluginName = DatabaseLayerTestUtils.SamplePlugin.class.getName();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(pluginName);
		Account account = DmlTest.initAccount();

		Test.startTest();
		try {
			// Updates will fail, since there isn't an Id set
			DatabaseLayer.Dml.doUpdate(account);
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
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoValueDefined() {
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(null);
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	@IsTest
	private static void shouldNotRunProcessorLogicIfNoSettingsDefined() {
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
		DatabaseLayer.Plugins.init();
		Account account = DmlTest.initAccount();

		Test.startTest();
		Database.SaveResult result = DatabaseLayer.Dml.doInsert(account);
		Test.stopTest();

		Assert.areEqual(true, result?.isSuccess(), 'DML failed: ' + result?.getErrors());
		DatabaseLayerTestUtils.DmlPluginSpy.assertCalls(0, 0, 0);
	}

	@IsTest
	private static void shouldSerializeDmlRequestForRecords() {
		// Plugins may log the request as JSON, though several of its fields don't serialize on their own
		Lead lead = DatabaseLayerTestUtils.initLead();
		List<Lead> leads = new List<Lead>{ lead };
		Dml.Request request = DatabaseLayer.Dml.initRequest(Dml.Operation.DO_INSERT, leads);

		Test.startTest();
		String requestJson = JSON.serialize(request);
		Test.stopTest();

		Assert.isNotNull(requestJson, 'Is not JSON serializable');
	}

	@IsTest
	private static void shouldSerializeDmlRequestForLeadConverts() {
		// Plugins may log the request as JSON, though several of its fields don't serialize on their own
		Lead lead = (Lead) new MockRecord(Lead.SObjectType)?.withId()?.toSObject();
		Database.LeadConvert leadToConvert = DmlTest.initLeadConvert(lead);
		List<Database.LeadConvert> leadsToConvert = new List<Database.LeadConvert>{ leadToConvert };
		Dml.Request request = DatabaseLayer.Dml.initRequest(Dml.Operation.DO_CONVERT, leadsToConvert);

		Test.startTest();
		String requestJson = JSON.serialize(request);
		Test.stopTest();

		Assert.isNotNull(requestJson, 'Is not JSON serializable');
	}

	// **** HELPER **** //
	/**
	 * @description Async and immediate DML accept only external objects since API v60.0, and this package has none
	 * @param error The exception thrown by the async or immediate DML call
	 */
	private static void assertInvalidEntityType(System.TypeException error) {
		Boolean isInvalidEntityType = error?.getMessage()?.contains('Invalid entity type');
		Assert.isTrue(isInvalidEntityType, 'Unexpected error: ' + error);
	}

	/**
	 * @description Finds a converted lead status, which lead conversion requires
	 * @return The status, or null if the org has none
	 */
	private static LeadStatus getConvertedStatus() {
		return [SELECT ApiName FROM LeadStatus WHERE IsConverted = TRUE LIMIT 1] ?? null;
	}

	/**
	 * @description Builds an unsaved account with the one field the platform requires
	 * @return The account
	 */
	private static Account initAccount() {
		return new Account(Name = 'Robinson Industries');
	}

	/**
	 * @description Builds a conversion of the lead to the org's converted status
	 * @param lead The saved lead to convert
	 * @return The lead conversion
	 */
	private static Database.LeadConvert initLeadConvert(Lead lead) {
		Database.LeadConvert leadToConvert = new Database.LeadConvert();
		leadToConvert?.setLeadId(lead?.Id);
		leadToConvert?.setConvertedStatus(CONVERTED_STATUS?.ApiName);
		return leadToConvert;
	}
}
