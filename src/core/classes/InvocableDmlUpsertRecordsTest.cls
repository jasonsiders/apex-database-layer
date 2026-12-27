@IsTest
private class InvocableDmlUpsertRecordsTest {
	static {
		// Custom metadata actually defined in the org should not interfere with this test:
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType);
	}

	// **** TESTS **** //
	@IsTest
	private static void shouldUpsertRecords() {
		Account existing = new Account(Name = 'Before');
		insert existing;
		existing.Name = 'After';
		InvocableDml.Input input = new InvocableDml.Input();
		input.recordCollection = new List<Account>{ existing, new Account(Name = 'New') };

		Test.startTest();
		InvocableDml.Output output = InvocableDmlUpsertRecordsTest.invoke(input);
		Test.stopTest();

		InvocableDmlResult updated = output?.resultCollection?.get(0);
		InvocableDmlResult created = output?.resultCollection?.get(1);
		Assert.isTrue(updated?.isSuccess, 'Existing record failed: ' + updated?.errors);
		Assert.isFalse(updated?.isCreated, 'Existing record was created');
		Assert.areEqual(existing?.Id, updated?.id, 'Result does not match its record');
		Assert.isTrue(created?.isSuccess, 'New record failed: ' + created?.errors);
		Assert.isTrue(created?.isCreated, 'New record was not created');
		Assert.isNotNull(output?.recordCollection?.get(1)?.Id, 'New record was not assigned an Id');
		Integer numUpserted = [SELECT COUNT() FROM Account WHERE Name IN ('After', 'New')];
		Assert.areEqual(2, numUpserted, 'Wrong # of upserted records');
	}

	@IsTest
	private static void shouldMergeRecordsThatShareAnIdAndInsertNewOnes() {
		Account existing = new Account(Name = 'Before');
		insert existing;
		InvocableDml.Input first = new InvocableDml.Input();
		first.recordCollection = new List<Account>{
			new Account(Id = existing?.Id, Name = 'After'),
			new Account(Name = 'New')
		};
		// Tests merging, not access: in USER_MODE, an org user who can't read or edit these fields fails it
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		first.accessLevel = 'SYSTEM_MODE';
		InvocableDml.Input second = new InvocableDml.Input();
		second.record = new Account(Id = existing?.Id, Phone = '555-0100');
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ first, second };

		Test.startTest();
		List<InvocableDml.Output> outputs = InvocableDmlUpsertRecords.invoke(inputs);
		Test.stopTest();

		InvocableDml.Output firstOutput = outputs?.get(0);
		InvocableDmlResult created = firstOutput?.resultCollection?.get(1);
		InvocableDmlResult merged = outputs?.get(1)?.result;
		Assert.areEqual(existing?.Id, firstOutput?.result?.id, 'First result does not match its record');
		Assert.isTrue(created?.isCreated, 'New record was not created: ' + created?.errors);
		Assert.areEqual(created?.id, firstOutput?.recordCollection?.get(1)?.Id, 'New record was not assigned its Id');
		Assert.isTrue(merged?.isSuccess, 'Second interview failed: ' + merged?.errors);
		Assert.areEqual(existing?.Id, merged?.id, 'Second result does not match its record');
		Account updated = [SELECT Name, Phone FROM Account WHERE Id = :existing.Id WITH SYSTEM_MODE];
		Assert.areEqual('After', updated?.Name, 'Lost the first record\'s field');
		Assert.areEqual('555-0100', updated?.Phone, 'Lost the second record\'s field');
	}

	@IsTest
	private static void shouldApplySettingsAndExternalIdField() {
		DatabaseLayerTestUtils.mockParameter('InvocableDmlSystemMode', 'true');
		DatabaseLayer.useMockDml();
		DatabaseLayerTestUtils.initDmlAndSoqlPlugins(DatabaseLayerTestUtils.SamplePlugin.class.getName());
		InvocableDml.Input input = new InvocableDml.Input();
		input.accessLevel = 'SYSTEM_MODE';
		input.allOrNone = false;
		// Field names are trimmed and case-insensitive:
		input.externalIdField = ' id ';
		input.record = new Account(Name = 'Test');

		Test.startTest();
		InvocableDmlUpsertRecordsTest.invoke(input);
		Test.stopTest();

		Dml.Request request = DatabaseLayerTestUtils.DmlPluginSpy?.lastDmlRequest;
		Assert.areEqual(Dml.Operation.DO_UPSERT, request?.operation, 'Wrong operation');
		Assert.areEqual(System.AccessLevel.SYSTEM_MODE, request?.accessLevel, 'Wrong access level');
		Assert.isFalse(request?.allOrNone, 'Wrong allOrNone');
		Assert.areEqual(Account.Id, request?.externalIdField, 'Wrong external ID field');
	}

	@IsTest
	private static void shouldThrowOnUnknownExternalIdField() {
		DatabaseLayer.useMockDml();
		InvocableDml.Input input = new InvocableDml.Input();
		input.externalIdField = 'Not_A_Real_Field__c';
		input.record = new Account(Name = 'Test');

		Test.startTest();
		try {
			InvocableDmlUpsertRecordsTest.invoke(input);
			Assert.fail('Did not throw a System.IllegalArgumentException');
		} catch (System.IllegalArgumentException expected) {
			// As expected...
		}
		Test.stopTest();

		List<SObject> upserted = MockDml.UPSERTED?.getRecords(Account.SObjectType);
		Assert.isTrue(upserted?.isEmpty(), 'Upserted on the wrong field');
	}

	@IsTest
	private static void shouldListMatchFields() {
		Test.startTest();
		List<InvocableDmlUpsertRecords.MatchField> matchFields = InvocableDmlUpsertRecords.getMatchFields('Contact');
		Test.stopTest();

		Map<String, InvocableDmlUpsertRecords.MatchField> fieldsByName = new Map<String, InvocableDmlUpsertRecords.MatchField>{};
		for (InvocableDmlUpsertRecords.MatchField matchField : matchFields) {
			fieldsByName?.put(matchField?.apiName, matchField);
		}
		// Contact.Email is a standard ID lookup field in every org:
		InvocableDmlUpsertRecords.MatchField email = fieldsByName?.get('Email');
		Assert.areEqual(Contact.Email?.getDescribe()?.getLabel(), email?.label, 'Wrong label for Email');
		Assert.isFalse(email?.isExternalId, 'Email is not an external ID');
		Boolean listsId = fieldsByName?.containsKey('Id');
		Boolean listsLastName = fieldsByName?.containsKey('LastName');
		Assert.isFalse(listsId, 'Listed Id, which the editor offers separately');
		Assert.isFalse(listsLastName, 'Listed a field that upserts cannot match on');
	}

	@IsTest
	private static void shouldThrowAuraHandledExceptionForUnknownObject() {
		Test.startTest();
		try {
			InvocableDmlUpsertRecords.getMatchFields('Not_A_Real_Object__c');
			Assert.fail('Did not throw a System.AuraHandledException');
		} catch (System.AuraHandledException expected) {
			// As expected...
		}
		Test.stopTest();
	}

	// **** HELPER **** //
	/**
	 * @description Runs the action for a single interview, since most tests need only one
	 * @param input The interview's input
	 * @return The interview's output
	 */
	private static InvocableDml.Output invoke(InvocableDml.Input input) {
		List<InvocableDml.Input> inputs = new List<InvocableDml.Input>{ input };
		return InvocableDmlUpsertRecords.invoke(inputs)?.get(0);
	}
}
