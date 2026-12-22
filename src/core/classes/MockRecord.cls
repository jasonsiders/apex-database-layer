/** @description Builds SObjects with values tests can't set directly, like Ids, read-only fields and related lists */
@SuppressWarnings('PMD.AvoidGlobalModifier,PMD.CognitiveComplexity,PMD.ExcessivePublicCount')
@IsTest
global class MockRecord {
	// **** CONSTANTS **** //
	/** @description The key of a record's Id in its untyped values */
	private static final String ID_TOKEN = 'Id';
	/** @description Counts the Ids generated in this transaction, so each one is unique */
	private static Integer numMockIds;
	/** @description The record's type, which its generated Id's key prefix comes from */
	private transient SObjectType objectType;
	/** @description Untyped field and relationship values, which toSObject deserializes into an SObject */
	private transient Map<String, Object> recordValues;

	static {
		numMockIds = 0;
	}

	// **** PUBLIC **** //
	@SuppressWarnings('PMD.PropertyNamingConventions')
	/** @description Mirrors SObject.Id, which every SObject has, even an untyped one */
	global Id Id {
		get {
			return (Id) this.get(ID_TOKEN);
		}
	}

	/**
	 * @description Constructor that creates a MockRecord from an existing SObject, preserving all field values
	 * @param realRecord The existing SObject to copy values from
	 */
	global MockRecord(SObject realRecord) {
		this.objectType = realRecord?.getSObjectType();
		this.recordValues = MockRecord.toUntypedValues(realRecord);
	}

	/**
	 * @description Constructor that creates an empty MockRecord for the specified SObject type
	 * @param objectType The SObjectType to create a mock record for
	 */
	global MockRecord(SObjectType objectType) {
		this(objectType?.newSObject());
	}

	/**
	 * @description Generates a unique mock record Id for the specified SObject type
	 * @param objectType The SObjectType to generate an Id for
	 * @return A unique mock Id following Salesforce Id format
	 */
	global static Id initRecordId(SObjectType objectType) {
		String prefix = objectType?.getDescribe(Schema.SObjectDescribeOptions.DEFERRED)?.getKeyPrefix();
		String suffix = String.valueOf(MockRecord.numMockIds++);
		// Build a valid 15-char Id, then let the platform normalize it to the full 18-char form. Its
		// case-insensitivity checksum is computed correctly this way; an all-numeric 18-char literal
		// has no valid checksum and is rejected by strict parsers (Id.valueOf, JSON deserialization).
		String zeroPadding = 0?.toString()?.repeat(15 - prefix?.length() - suffix?.length());
		String fifteenCharId = prefix + zeroPadding + suffix;
		return Id.valueOf(fifteenCharId);
	}

	/**
	 * @description Adds multiple records to a related list for SOQL simulation
	 * @param relationship The child relationship to add records to
	 * @param records List of SObject records to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(Schema.ChildRelationship relationship, List<SObject> records) {
		return this.addUntypedChildRecords(relationship, records);
	}

	/**
	 * @description Adds multiple records to a related list using a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param records List of SObject records to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(SObjectField lookupField, List<SObject> records) {
		Schema.ChildRelationship relationship = this.getChildRelationship(lookupField);
		return this.addToRelatedList(relationship, records);
	}

	/**
	 * @description Adds a single record to a related list for SOQL simulation
	 * @param relationship The child relationship to add the record to
	 * @param record The SObject record to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(Schema.ChildRelationship relationship, SObject record) {
		return this.addToRelatedList(relationship, new List<SObject>{ record });
	}

	/**
	 * @description Adds a single record to a related list using a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param record The SObject record to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(SObjectField lookupField, SObject record) {
		return this.addToRelatedList(lookupField, new List<SObject>{ record });
	}

	/**
	 * @description Adds multiple MockRecord instances to a related list
	 * @param relationship The child relationship to add records to
	 * @param mocks List of MockRecord instances to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(Schema.ChildRelationship relationship, List<MockRecord> mocks) {
		return this.addUntypedChildRecords(relationship, mocks);
	}

	/**
	 * @description Adds multiple MockRecord instances to a related list using a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param records List of MockRecord instances to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(SObjectField lookupField, List<MockRecord> records) {
		Schema.ChildRelationship relationship = this.getChildRelationship(lookupField);
		return this.addToRelatedList(relationship, records);
	}

	/**
	 * @description Adds a single MockRecord instance to a related list
	 * @param relationship The child relationship to add the record to
	 * @param record The MockRecord instance to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(Schema.ChildRelationship relationship, MockRecord record) {
		return this.addToRelatedList(relationship, new List<MockRecord>{ record });
	}

	/**
	 * @description Adds a single MockRecord instance to a related list using a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param record The MockRecord instance to add
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord addToRelatedList(SObjectField lookupField, MockRecord record) {
		return this.addToRelatedList(lookupField, new List<MockRecord>{ record });
	}

	/**
	 * @description Retrieves the value of the specified field
	 * @param parameterName The field name to retrieve
	 * @return The current value of the field
	 */
	global Object get(String parameterName) {
		return this.recordValues?.get(parameterName);
	}

	/**
	 * @description Retrieves the value of the specified SObjectField
	 * @param field The SObjectField to retrieve
	 * @return The current value of the field
	 */
	global Object get(SObjectField field) {
		return this.get(field?.toString());
	}

	/**
	 * @description Retrieves the parent record for the specified lookup field
	 * @param lookupField The lookup field to retrieve the parent for
	 * @return The parent SObject record
	 */
	global SObject getLookup(SObjectField lookupField) {
		String relationshipName = lookupField?.getDescribe()?.getRelationshipName();
		return (SObject) this.get(relationshipName);
	}

	/**
	 * @description Retrieves the related list for the specified child relationship
	 * @param relationship The child relationship to retrieve records for
	 * @return List of SObject records in the related list
	 */
	global List<SObject> getRelatedList(Schema.ChildRelationship relationship) {
		String relationshipName = relationship?.getRelationshipName();
		MockRecord.RelatedList relatedList = (MockRecord.RelatedList) this.get(relationshipName);
		return relatedList?.getRecords();
	}

	/**
	 * @description Retrieves the related list for the specified lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @return List of SObject records in the related list
	 */
	global List<SObject> getRelatedList(SObjectField lookupField) {
		Schema.ChildRelationship relationship = this.getChildRelationship(lookupField);
		return this.getRelatedList(relationship);
	}

	/**
	 * @description Sets multiple field values at once
	 * @param incomingValues Map of field names to values
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setField(Map<String, Object> incomingValues) {
		this.recordValues?.putAll(incomingValues);
		return this;
	}

	/**
	 * @description Sets a single field value
	 * @param fieldName The field name to set
	 * @param value The value to set
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setField(String fieldName, Object value) {
		return this.setField(new Map<String, Object>{ fieldName => value });
	}

	/**
	 * @description Sets a field value using SObjectField reference
	 * @param field The SObjectField to set
	 * @param value The value to set
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setField(SObjectField field, Object value) {
		return this.setField(field?.toString(), value);
	}

	/**
	 * @description Sets the lookup and its parent, as a query like `SELECT Account.Name FROM Contact` returns them
	 * @param lookupField The lookup field that defines the relationship
	 * @param parent The parent SObject to associate
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setLookup(SObjectField lookupField, SObject parent) {
		return this.addUntypedParentRecord(lookupField, parent);
	}

	/**
	 * @description Sets a parent lookup relationship using a MockRecord
	 * @param lookupField The lookup field that defines the relationship
	 * @param parent The parent MockRecord to associate
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setLookup(SObjectField lookupField, MockRecord parent) {
		return this.addUntypedParentRecord(lookupField, parent);
	}

	/**
	 * @description Replaces the related list, as `SELECT (SELECT Id FROM Contacts) FROM Account` returns it
	 * @param relationship The child relationship to set records for
	 * @param relatedRecords List of SObjects for the related list
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setRelatedList(Schema.ChildRelationship relationship, List<SObject> relatedRecords) {
		return this.setUntypedChildRecords(relationship, relatedRecords);
	}

	/**
	 * @description Sets a related list using SObjects and a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param relatedRecords List of SObjects for the related list
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setRelatedList(SObjectField lookupField, List<SObject> relatedRecords) {
		Schema.ChildRelationship relationship = this.getChildRelationship(lookupField);
		return this.setRelatedList(relationship, relatedRecords);
	}

	/**
	 * @description Sets a related list using MockRecords and a child relationship
	 * @param relationship The child relationship to set records for
	 * @param relatedRecords List of MockRecords for the related list
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setRelatedList(Schema.ChildRelationship relationship, List<MockRecord> relatedRecords) {
		return this.setUntypedChildRecords(relationship, relatedRecords);
	}

	/**
	 * @description Sets a related list using MockRecords and a lookup field
	 * @param lookupField The lookup field that defines the relationship
	 * @param relatedRecords List of MockRecords for the related list
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord setRelatedList(SObjectField lookupField, List<MockRecord> relatedRecords) {
		Schema.ChildRelationship relationship = this.getChildRelationship(lookupField);
		return this.setRelatedList(relationship, relatedRecords);
	}

	/**
	 * @description Deserializes the values into an SObject, which is how read-only fields get set
	 * @return The built SObject with all configured field values
	 */
	global SObject toSObject() {
		String serialized = JSON.serialize(this.recordValues, false);
		return (SObject) JSON.deserialize(serialized, SObject.class);
	}

	/**
	 * @description Generates and sets a unique Id for this record if one doesn't already exist
	 * @return This MockRecord instance for method chaining
	 */
	global MockRecord withId() {
		Id recordId = this.Id ?? MockRecord.initRecordId(this.objectType);
		return this.setField(ID_TOKEN, recordId);
	}

	/**
	 * @description Delegates to the underlying SObject, so a mock equals the record it builds
	 * @param obj The object to compare with
	 * @return True if the underlying SObject equals the object
	 */
	global Boolean equals(Object obj) {
		return this.toSObject()?.equals(obj);
	}

	/**
	 * @description Matches the underlying SObject's hash code, to stay consistent with equals
	 * @return The underlying SObject's hash code
	 */
	global override Integer hashCode() {
		return this.toSObject()?.hashCode();
	}

	/**
	 * @description Delegates to the underlying SObject, so debug output shows the record it builds
	 * @return The underlying SObject's string form
	 */
	global override String toString() {
		return this.toSObject()?.toString();
	}

	// **** PRIVATE **** //
	/**
	 * @description Untyped values can hold read-only fields and relationships, which tests can't set on an SObject
	 * @param realRecord The SObject to copy values from
	 * @return The record's field values, keyed by field name
	 */
	private static Map<String, Object> toUntypedValues(SObject realRecord) {
		String serialized = JSON.serialize(realRecord, false);
		return (Map<String, Object>) JSON.deserializeUntyped(serialized);
	}

	/**
	 * @description Untyped, so the SObject and MockRecord overloads share it
	 * @param relationship The child relationship to add records to
	 * @param untypedListOfRecords A List<SObject> or List<MockRecord> to add
	 * @return This MockRecord instance for method chaining
	 */
	private MockRecord addUntypedChildRecords(Schema.ChildRelationship relationship, Object untypedListOfRecords) {
		String relationshipName = relationship?.getRelationshipName();
		MockRecord.RelatedList relatedList = (MockRecord.RelatedList) this.get(relationshipName) ??
			new MockRecord.RelatedList();
		relatedList?.add(untypedListOfRecords);
		this.setField(relationshipName, relatedList);
		return this;
	}

	/**
	 * @description Untyped, so the SObject and MockRecord overloads share it
	 * @param lookupField The lookup field that defines the relationship
	 * @param mockOrRealRecord The parent, as an SObject or MockRecord
	 * @return This MockRecord instance for method chaining
	 */
	private MockRecord addUntypedParentRecord(SObjectField lookupField, Object mockOrRealRecord) {
		Id parentId = (mockOrRealRecord instanceof MockRecord)
			? ((MockRecord) mockOrRealRecord)?.Id
			: ((SObject) mockOrRealRecord)?.Id;
		this.setField(lookupField, parentId);
		String relationshipName = lookupField?.getDescribe()?.getRelationshipName();
		return this.setField(relationshipName, mockOrRealRecord);
	}

	/**
	 * @description Finds the child relationship on this record's type that the lookup field defines
	 * @param lookupField The lookup field on the child object
	 * @return The matching child relationship
	 */
	private Schema.ChildRelationship getChildRelationship(SObjectField lookupField) {
		return DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(lookupField);
	}

	/**
	 * @description Untyped, so the SObject and MockRecord overloads share it
	 * @param relationship The child relationship to set records for
	 * @param mockOrRealRecords A List<SObject> or List<MockRecord> that replaces the related list
	 * @return This MockRecord instance for method chaining
	 */
	private MockRecord setUntypedChildRecords(Schema.ChildRelationship relationship, Object mockOrRealRecords) {
		String relationshipName = relationship?.getRelationshipName();
		MockRecord.RelatedList emptyList = new MockRecord.RelatedList();
		// addUntypedChildRecords appends, so clear any earlier related list first
		this.setField(relationshipName, emptyList);
		return this.addUntypedChildRecords(relationship, mockOrRealRecords);
	}

	/** @description Serializes like a queried related list, so toSObject can deserialize it into the parent */
	private class RelatedList {
		/** @description Part of a queried related list's JSON; always true, since a mock has no more pages */
		private Boolean done;
		/** @description Transient, since the records property serializes them as SObjects */
		private transient List<MockRecord> mockRecords;
		/** @description Transient, since the records property serializes them */
		private transient List<SObject> realRecords;
		/** @description Part of a queried related list's JSON */
		private List<SObject> records {
			get {
				return this.getRecords();
			}
		}
		/** @description Part of a queried related list's JSON */
		private Integer totalSize {
			get {
				return this.getSize();
			}
		}

		/** @description Starts empty and complete */
		private RelatedList() {
			this.done = true;
			this.mockRecords = new List<MockRecord>{};
			this.realRecords = new List<SObject>{};
		}

		/**
		 * @description Untyped, so the SObject and MockRecord overloads share it
		 * @param incoming A List<SObject> or List<MockRecord> to add
		 * @return This RelatedList instance for method chaining
		 */
		private RelatedList add(Object incoming) {
			if (incoming instanceof List<MockRecord>) {
				List<MockRecord> mocks = (List<MockRecord>) incoming;
				this.mockRecords?.addAll(mocks);
			} else {
				List<SObject> incomingRecords = (List<SObject>) incoming;
				this.realRecords?.addAll(incomingRecords);
			}
			return this;
		}

		/**
		 * @description Combines the real records and the mocks' SObjects
		 * @return Every record in the related list
		 */
		private List<SObject> getRecords() {
			List<SObject> results = new List<SObject>{};
			results?.addAll(this.realRecords);
			for (MockRecord mockRecord : this.mockRecords) {
				SObject record = mockRecord?.toSObject();
				results?.add(record);
			}
			return results;
		}

		/**
		 * @description Counts both the real records and the mocks
		 * @return The number of records in the related list
		 */
		private Integer getSize() {
			Integer numMocks = this.mockRecords?.size() ?? 0;
			Integer numRecords = this.realRecords?.size() ?? 0;
			return numMocks + numRecords;
		}
	}
}
