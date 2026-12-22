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
	private static void shouldGetFieldValue() {
		String accountName = 'John Doe Enterprises';
		MockRecord accountMock = new MockRecord(Account.SObjectType)?.setField(Account.Name, accountName);

		Test.startTest();
		Object name = accountMock?.get(Account.Name);
		Test.stopTest();

		Assert.areEqual(accountName, name, 'Wrong Name value');
	}

	@IsTest
	private static void shouldGetLookup() {
		User owner = new User(Id = UserInfo.getUserId());
		MockRecord accountMock = new MockRecord(Account.SObjectType)?.setLookup(Account.OwnerId, owner);

		Test.startTest();
		User parent = (User) accountMock?.getLookup(Account.OwnerId);
		Test.stopTest();

		Assert.areEqual(owner?.Id, parent?.Id, 'Wrong OwnerId value');
	}

	@IsTest
	private static void shouldGetRelatedList() {
		Contact contact = (Contact) new MockRecord(Contact.SObjectType)?.withId()?.toSObject();
		MockRecord accountMock = new MockRecord(Account.SObjectType)
			?.setRelatedList(Schema.Contact.AccountId, new List<Contact>{ contact });

		Test.startTest();
		List<Contact> contacts = accountMock?.getRelatedList(Schema.Contact.AccountId);
		Test.stopTest();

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
		for (Integer index = 0; index < 3; index++) {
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

		Map<Id, Contact> contactsById = new Map<Id, Contact>(account?.Contacts);
		Boolean hasMockContact = contactsById?.containsKey(mockContact?.Id);
		Boolean hasRealContact = contactsById?.containsKey(realContact?.Id);
		Assert.areEqual(2, contactsById?.size(), 'Wrong # of Contacts');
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
		Id recordId = MockRecord.initRecordId(Account.SObjectType);
		Test.stopTest();

		// A generated Id must survive strict re-parsing; callers that serialize an Id
		// and deserialize it back (e.g. casting an aggregate result) otherwise hit "malformed id"
		String serialized = JSON.serialize(recordId);
		Id roundTripped = (Id) JSON.deserialize(serialized, Id.class);
		String recordIdText = String.valueOf(recordId);
		Assert.areEqual(18, recordIdText?.length(), 'Id should be the full 18-char form');
		Assert.areEqual(Account.SObjectType, recordId?.getSObjectType(), 'Wrong key prefix');
		Assert.areEqual(recordId, roundTripped, 'Id did not survive strict JSON parsing');
	}

	@IsTest
	private static void shouldGenerateUniqueIds() {
		Test.startTest();
		Id firstId = MockRecord.initRecordId(Account.SObjectType);
		Id secondId = MockRecord.initRecordId(Account.SObjectType);
		Test.stopTest();

		Assert.areNotEqual(firstId, secondId, 'Generated Ids were not unique');
	}

	@IsTest
	private static void shouldUseUnderlyingSObjectHashCode() {
		MockRecord mock = new MockRecord(Account.SObjectType)?.withId();
		Account account = (Account) mock?.toSObject();

		Test.startTest();
		Integer hashCode = mock?.hashCode();
		Test.stopTest();

		Assert.areEqual(account?.hashCode(), hashCode, 'Wrong hashCode value');
	}

	@IsTest
	private static void shouldUseUnderlyingSObjectString() {
		MockRecord mock = new MockRecord(Account.SObjectType)?.withId();
		Account account = (Account) mock?.toSObject();

		Test.startTest();
		String text = mock?.toString();
		Test.stopTest();

		Assert.areEqual(account?.toString(), text, 'Wrong toString value');
	}
}
