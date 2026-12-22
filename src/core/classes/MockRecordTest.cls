@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest
private class MockRecordTest {
	// **** TESTS **** //
	@IsTest
	private static void shouldMockNewRecords() {
		String accountName = 'John Doe Enterprises';
		DateTime now = DateTime.now();
		Contact mockContact = (Contact) new MockRecord(Contact.SObjectType)?.toSObject();
		User owner = new User(Id = UserInfo.getUserId());
		MockRecord accountMock = new MockRecord(Account.SObjectType)
			?.setField(Account.Name, accountName)
			?.setField(Account.CreatedDate, now)
			?.setLookup(Account.OwnerId, owner)
			?.setRelatedList(Contact.AccountId, new List<Contact>{ mockContact })
			?.withId();

		Test.startTest();
		Account mockAccount = (Account) accountMock?.toSObject();
		Test.stopTest();

		Assert.areEqual(accountName, mockAccount?.Name, 'Did not set ordinary field');
		Assert.areEqual(now, mockAccount?.CreatedDate, 'Did not set read-only field');
		Assert.areEqual(UserInfo.getUserId(), mockAccount?.OwnerId, 'Did not set lookup field');
		Assert.areNotEqual(null, mockAccount?.Owner, 'Did not set lookup relationship');
		Assert.areEqual(1, mockAccount?.Contacts?.size(), 'Did not set related list');
	}

	@IsTest
	private static void shouldMockExistingRecord() {
		Account existingAccount = new Account(BillingCountry = 'US', Name = 'John Doe Enterprises');

		Test.startTest();
		Account mockedAccount = (Account) new MockRecord(existingAccount)
			?.setField(Account.BillingCountry, 'UK')
			?.withId()
			?.toSObject();
		Test.stopTest();

		Assert.areEqual(existingAccount?.Name, mockedAccount?.Name, 'Did not retain existing value');
		Assert.areEqual('UK', mockedAccount?.BillingCountry, 'Did not overwrite existing value');
		Assert.areNotEqual(null, mockedAccount?.Id, 'Did not set Id');
	}

	@IsTest
	private static void shouldGetValuesFromMockRecord() {
		String accountName = 'John Doe Enterprises';
		DateTime now = DateTime.now();
		Contact contact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
		User owner = new User(Id = UserInfo.getUserId());
		MockRecord accountMock = new MockRecord(Account.SObjectType)
			?.setField(Account.Name, accountName)
			?.setField(Account.CreatedDate, now)
			?.setLookup(Account.OwnerId, owner)
			?.setRelatedList(Schema.Contact.AccountId, new List<Contact>{ contact })
			?.withId();

		Test.startTest();
		Object name = accountMock?.get(Account.Name);
		User lookup = (User) accountMock?.getLookup(Account.OwnerId);
		List<Contact> contacts = accountMock?.getRelatedList(Schema.Contact.AccountId);
		Test.stopTest();

		Assert.areEqual(accountName, name, 'Wrong Name value');
		Assert.areEqual(owner?.Id, lookup?.Id, 'Wrong OwnerId value');
		Assert.areEqual(1, contacts?.size(), 'Wrong # of Contacts');
		Assert.areEqual(contact?.Id, contacts?.get(0)?.Id, 'Wrong Contact Id');
	}

	@IsTest
	private static void shouldAddToExistingRelatedList() {
		Contact firstContact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
		Contact secondContact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
		MockRecord accountMock = new MockRecord(Account.SObjectType)
			?.setRelatedList(Contact.AccountId, new List<Contact>{ firstContact })
			?.withId();

		Test.startTest();
		accountMock?.addToRelatedList(Contact.AccountId, secondContact);
		Test.stopTest();

		List<Contact> contacts = accountMock?.getRelatedList(Contact.AccountId);
		Map<Id, Contact> contactsById = new Map<Id, Contact>(contacts);
		Boolean hasSecondContact = contactsById?.containsKey(secondContact?.Id);
		Assert.areEqual(2, contactsById?.size(), 'Wrong # of Contacts');
		Assert.areEqual(true, hasSecondContact, 'Did not add Contact to related list');
	}

	@IsTest
	private static void shouldSetRelatedListWithMockRecords() {
		List<MockRecord> mockContacts = new List<MockRecord>{};
		for (Integer i = 0; i < 3; i++) {
			MockRecord mockContact = new MockRecord(Contact.SObjectType)?.withId();
			mockContacts?.add(mockContact);
		}

		Test.startTest();
		Account account = (Account) new MockRecord(Account.SObjectType)
			?.setRelatedList(Contact.AccountId, mockContacts)
			?.withId()
			?.toSObject();
		Test.stopTest();

		Assert.areEqual(mockContacts?.size(), account?.Contacts?.size(), 'Wrong # of Contacts');
	}

	@IsTest
	private static void shouldAddMockRecordToRelatedList() {
		MockRecord mockContact = new MockRecord(Contact.SObjectType)?.withId();

		Test.startTest();
		Account account = (Account) new MockRecord(Account.getSObjectType())
			?.addToRelatedList(Contact.AccountId, mockContact)
			?.withId()
			?.toSObject();
		Test.stopTest();

		Assert.areEqual(1, account?.Contacts?.size(), 'Wrong # of Contacts');
		Assert.areEqual(mockContact?.Id, account?.Contacts?.get(0)?.Id, 'Wrong Contact Id');
	}

	@IsTest
	private static void shouldAddMockAndRealRecordsToRelatedList() {
		MockRecord mockContact = new MockRecord(Contact.SObjectType)?.withId();
		Contact realContact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
		MockRecord mockAccount = new MockRecord(Account.SObjectType)?.withId();
		Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(
			Contact.AccountId
		);

		Test.startTest();
		Account account = (Account) mockAccount
			?.addToRelatedList(relationship, mockContact)
			?.addToRelatedList(relationship, realContact)
			?.toSObject();
		Test.stopTest();

		Map<Id, Contact> contacts = new Map<Id, Contact>(account?.Contacts);
		Boolean hasMockContact = contacts?.containsKey(mockContact?.Id);
		Boolean hasRealContact = contacts?.containsKey(realContact?.Id);
		Assert.areEqual(2, contacts?.size(), 'Wrong # of Contacts');
		Assert.isTrue(hasMockContact, 'Did not add mock Contact to related list');
		Assert.isTrue(hasRealContact, 'Did not add real Contact to related list');
	}

	@IsTest
	private static void shouldAddMockRecordsToLookup() {
		MockRecord mockAccount = new MockRecord(Account.SObjectType)?.withId();

		Test.startTest();
		Contact contact = (Contact) new MockRecord(Contact.SObjectType)
			?.setLookup(Contact.AccountId, mockAccount)
			?.withId()
			?.toSObject();
		Test.stopTest();

		Assert.areEqual(mockAccount?.Id, contact?.AccountId, 'Did not set lookup id value');
		Assert.areEqual(mockAccount?.Id, contact?.Account?.Id, 'Did not set lookup relationship');
	}

	@IsTest
	private static void shouldGenerateStrictlyValidIds() {
		Test.startTest();
		Id firstId = MockRecord.initRecordId(Account.SObjectType);
		Id secondId = MockRecord.initRecordId(Account.SObjectType);
		Test.stopTest();

		// A generated Id must be unique and survive strict re-parsing; callers that serialize an Id
		// and deserialize it back (e.g. casting an aggregate result) otherwise hit "malformed id"
		String serialized = JSON.serialize(firstId);
		Id roundTripped = (Id) JSON.deserialize(serialized, Id.class);
		String firstIdText = String.valueOf(firstId);
		Assert.areEqual(18, firstIdText?.length(), 'Id should be the full 18-char form');
		Assert.areEqual(Account.SObjectType, firstId?.getSObjectType(), 'Wrong key prefix');
		Assert.areEqual(firstId, roundTripped, 'Id did not survive strict JSON parsing');
		Assert.areNotEqual(firstId, secondId, 'Generated Ids were not unique');
	}

	@IsTest
	private static void shouldUseUnderlyingSObjectForObjectMethods() {
		MockRecord mock = new MockRecord(Account.SObjectType)?.withId();
		Account account = (Account) mock?.toSObject();

		Test.startTest();
		Integer hashCode = mock?.hashCode();
		String text = mock?.toString();
		Test.stopTest();

		Assert.areEqual(account?.hashCode(), hashCode, 'Wrong hashCode value');
		Assert.areEqual(account?.toString(), text, 'Wrong toString value');
	}
}
