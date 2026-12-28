/**
 * @description Simulates duplicate detection, so tests don't depend on the org's duplicate rules
 * Tests build each object type's results, matches, errors, and field differences with a fluent API
 */
@IsTest
global class MockDuplicates extends Duplicates {
	// **** PUBLIC **** //
	/**
	 * @description Deprecated: use `MockDatabase.Duplicates.simulator` instead, which this returns; it will be removed in v5.0.0
	 * The simulator that decides each record's result; a BaseSimulator unless a test sets its own
	 */
	global static MockDuplicates.Simulator simulator {
		get {
			return MockDatabase.Duplicates?.simulator;
		}
	}

	/**
	 * @description Reach it through DatabaseLayer.Duplicates after DatabaseLayer.useMocks()
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockDuplicates(DatabaseLayer factory) {
		super(factory);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Duplicates.setMock()` instead, which this calls; it will be removed in v5.0.0
	 * Sets a custom simulator to control duplicate detection behavior in tests
	 * @param simulator The custom simulator implementation
	 * @return The configured simulator instance
	 */
	global static MockDuplicates.Simulator setMock(MockDuplicates.Simulator simulator) {
		return MockDatabase.Duplicates?.setMock(simulator);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Duplicates.setMock()` instead, which this calls; it will be removed in v5.0.0
	 * Returns the current BaseSimulator, or installs a new one in place of any other simulator
	 * @return The BaseSimulator instance
	 */
	global static MockDuplicates.BaseSimulator setMock() {
		return MockDatabase.Duplicates?.setMock();
	}

	/**
	 * @description Builds a request that asks the simulator instead of Datacloud
	 * @param records The records to check for duplicates
	 * @return The simulated request
	 */
	public override Duplicates.Request initRequest(List<SObject> records) {
		return new MockDuplicates.Request(records);
	}

	/** @description A mock name-value pair on a match record, with up() and toTop() back to its parents */
	global class AdditionalInformationMap extends Duplicates.AdditionalInformationMap {
		/** @description The match record this belongs to, for up() */
		private transient MockDuplicates.MatchRecord parent;

		/**
		 * @description Built through MatchRecord.addAdditionalInfo, which links it to its parent
		 * @param parent The match record this belongs to
		 * @param name The entry's name
		 * @param value The entry's value
		 */
		private AdditionalInformationMap(MockDuplicates.MatchRecord parent, String name, String value) {
			super(null);
			this.setName(name);
			this.setValue(value);
			this.parent = parent;
		}

		/**
		 * @description Sets the name of this additional information entry
		 * @param name The name to set
		 * @return This instance for method chaining
		 */
		global MockDuplicates.AdditionalInformationMap setName(String name) {
			this.name = name;
			return this;
		}

		/**
		 * @description Sets the value of this additional information entry
		 * @param value The value to set
		 * @return This instance for method chaining
		 */
		global MockDuplicates.AdditionalInformationMap setValue(String value) {
			this.value = value;
			return this;
		}

		/**
		 * @description Navigates back to the top-level FindDuplicatesResult
		 * @return The FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult toTop() {
			return this.up()?.toTop();
		}

		/**
		 * @description Navigates back to the parent MatchRecord
		 * @return The parent MatchRecord instance
		 */
		global MockDuplicates.MatchRecord up() {
			return this.parent;
		}
	}

	/**
	 * @description The values Datacloud.FieldDiff.getDifference() returns, without their IS_ prefix
	 * See https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_Datacloud_FieldDiff.htm
	 */
	global enum DiffType {
		IS_DIFFERENT,
		IS_NULL,
		IS_SAME
	}

	/** @description A mock duplicate rule's result, with its matches and save behavior */
	global class DuplicateResult extends Duplicates.DuplicateResult {
		/** @description The result this rule belongs to, for up() */
		private transient MockDuplicates.FindDuplicatesResult parent;
		/** @description The object the rule checks, which addMatch() uses by default */
		private transient SObjectType objectType;

		/**
		 * @description Built through FindDuplicatesResult.addRule, with a mock rule name that allows saving
		 * @param parent The result this rule belongs to
		 * @param objectType The object the rule checks
		 */
		private DuplicateResult(MockDuplicates.FindDuplicatesResult parent, SObjectType objectType) {
			super(null);
			this.duplicateRuleEntityType = objectType?.toString();
			this.matchResults = new List<Duplicates.MatchResult>{};
			this.objectType = objectType;
			this.parent = parent;
			this.setErrorMessage('Duplicate Alert');
			this.setRuleName('Mock_' + objectType + '_Duplicate_Rule');
			this.setSaveBehavior(MockDuplicates.SaveBehavior.ALLOW);
		}

		/**
		 * @description Adds a match result for a specific SObjectType
		 * @param objectType The SObjectType associated with the match result
		 * @return The created MatchResult instance for method chaining
		 */
		global MockDuplicates.MatchResult addMatch(SObjectType objectType) {
			MockDuplicates.MatchResult match = new MockDuplicates.MatchResult(this, objectType);
			this.matchResults?.add(match);
			return match;
		}

		/**
		 * @description Adds a match result for the current duplicate rule's SObjectType
		 * @return The created MatchResult instance for method chaining
		 */
		global MockDuplicates.MatchResult addMatch() {
			return this.addMatch(this.objectType);
		}

		/**
		 * @description Removes all match results from this duplicate rule result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.DuplicateResult clearMatches() {
			this.matchResults?.clear();
			return this;
		}

		/**
		 * @description Sets the error message for this duplicate rule result
		 * @param errorMessage The error message to display
		 * @return This instance for method chaining
		 */
		global MockDuplicates.DuplicateResult setErrorMessage(String errorMessage) {
			this.errorMessage = errorMessage;
			return this;
		}

		/**
		 * @description Sets the duplicate rule name
		 * @param ruleName The name of the duplicate rule
		 * @return This instance for method chaining
		 */
		global MockDuplicates.DuplicateResult setRuleName(String ruleName) {
			this.duplicateRule = ruleName;
			return this;
		}

		/**
		 * @description Sets whether records can be saved despite duplicates
		 * @param behavior The save behavior (ALLOW or BLOCK)
		 * @return This instance for method chaining
		 */
		global MockDuplicates.DuplicateResult setSaveBehavior(MockDuplicates.SaveBehavior behavior) {
			this.allowSave = (behavior == MockDuplicates.SaveBehavior.ALLOW);
			return this;
		}

		/**
		 * @description Navigates back to the top-level FindDuplicatesResult
		 * @return The FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult toTop() {
			return this.up();
		}

		/**
		 * @description Navigates back to the parent FindDuplicatesResult
		 * @return The parent FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult up() {
			return this.parent;
		}
	}

	/** @description A mock field difference on a match record */
	global class FieldDiff extends Duplicates.FieldDiff {
		/** @description The match record this belongs to, for up() */
		private transient MockDuplicates.MatchRecord parent;

		/**
		 * @description Built through MatchRecord.addFieldDiff, which links it to its parent
		 * @param parent The match record this belongs to
		 * @param name The field's API name
		 * @param difference How the field differs
		 */
		private FieldDiff(MockDuplicates.MatchRecord parent, String name, MockDuplicates.DiffType difference) {
			super(null);
			this.parent = parent;
			this.setDifference(difference);
			this.setName(name);
		}

		/**
		 * @description Sets the type of difference for this field
		 * @param difference The difference type (IS_DIFFERENT, IS_NULL, or IS_SAME)
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FieldDiff setDifference(MockDuplicates.DiffType difference) {
			this.difference = difference?.name()?.removeStart('IS_');
			return this;
		}

		/**
		 * @description Sets the API name of the field
		 * @param name The field API name
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FieldDiff setName(String name) {
			this.name = name;
			return this;
		}

		/**
		 * @description Navigates back to the top-level FindDuplicatesResult
		 * @return The FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult toTop() {
			return this.up()?.toTop();
		}

		/**
		 * @description Navigates back to the parent MatchRecord
		 * @return The parent MatchRecord instance
		 */
		global MockDuplicates.MatchRecord up() {
			return this.parent;
		}
	}

	/** @description A mock top-level result for one record, with its duplicate rule results and errors */
	global virtual class FindDuplicatesResult extends Duplicates.FindDuplicatesResult {
		/** @description The object this result applies to, which addRule() uses by default */
		private transient SObjectType objectType;

		/**
		 * @description Starts with no rule results or errors
		 * @param objectType The SObjectType this result applies to
		 */
		global FindDuplicatesResult(SObjectType objectType) {
			super(null);
			this.duplicateResults = new List<Duplicates.DuplicateResult>{};
			this.errors = new List<Database.Error>{};
			this.objectType = objectType;
		}

		/**
		 * @description Adds a duplicate rule result for a specific object type
		 * @param objectType The SObjectType this rule applies to
		 * @return The created DuplicateResult instance for method chaining
		 */
		global MockDuplicates.DuplicateResult addRule(SObjectType objectType) {
			MockDuplicates.DuplicateResult rule = new MockDuplicates.DuplicateResult(this, objectType);
			this.duplicateResults?.add(rule);
			return rule;
		}

		/**
		 * @description Adds a duplicate rule result for the default object type
		 * @return The created DuplicateResult instance for method chaining
		 */
		global MockDuplicates.DuplicateResult addRule() {
			return this.addRule(this.objectType);
		}

		/**
		 * @description Adds an error to the result
		 * @param error The exception to convert to a Database.Error
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FindDuplicatesResult addError(Exception error) {
			Database.Error databaseError = new MockError(error)?.toDatabaseError();
			this.errors?.add(databaseError);
			return this;
		}

		/**
		 * @description Adds a generic HandledException error to the result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FindDuplicatesResult addError() {
			Exception error = new System.HandledException();
			return this.addError(error);
		}

		/**
		 * @description Removes all errors from the result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FindDuplicatesResult clearErrors() {
			this.errors?.clear();
			return this;
		}

		/**
		 * @description Removes all duplicate rule results
		 * @return This instance for method chaining
		 */
		global MockDuplicates.FindDuplicatesResult clearDuplicateResults() {
			this.duplicateResults?.clear();
			return this;
		}
	}

	/** @description A mock matching record, with its confidence, field differences, and additional information */
	global class MatchRecord extends Duplicates.MatchRecord {
		/** @description The match result this belongs to, for up() */
		private transient MockDuplicates.MatchResult parent;

		/**
		 * @description Built through MatchResult.addRecord, with 100% confidence
		 * @param parent The match result this belongs to
		 * @param record The matching record
		 */
		private MatchRecord(MockDuplicates.MatchResult parent, SObject record) {
			super(null);
			this.additionalInformation = new List<MockDuplicates.AdditionalInformationMap>{};
			this.fieldDiffs = new List<MockDuplicates.FieldDiff>{};
			this.parent = parent;
			this.record = record;
			this.setConfidence(100.0);
		}

		/**
		 * @description Adds additional information metadata to this match record
		 * @param name The name of the additional information
		 * @param value The value of the additional information
		 * @return The created AdditionalInformationMap instance for method chaining
		 */
		global MockDuplicates.AdditionalInformationMap addAdditionalInfo(String name, String value) {
			MockDuplicates.AdditionalInformationMap informationMap = new MockDuplicates.AdditionalInformationMap(
				this,
				name,
				value
			);
			this.additionalInformation?.add(informationMap);
			return informationMap;
		}

		/**
		 * @description Adds a field difference to this match record
		 * @param fieldName The API name of the field
		 * @param difference The type of difference (IS_DIFFERENT, IS_NULL, or IS_SAME)
		 * @return The created FieldDiff instance for method chaining
		 */
		global MockDuplicates.FieldDiff addFieldDiff(String fieldName, MockDuplicates.DiffType difference) {
			MockDuplicates.FieldDiff diff = new MockDuplicates.FieldDiff(this, fieldName, difference);
			this.fieldDiffs?.add(diff);
			return diff;
		}

		/**
		 * @description Adds a field difference to this match record
		 * @param field The SObjectField to add to the match record
		 * @param difference The type of difference (IS_DIFFERENT, IS_NULL, or IS_SAME)
		 * @return The created FieldDiff instance for method chaining
		 */
		global MockDuplicates.FieldDiff addFieldDiff(SObjectField field, MockDuplicates.DiffType difference) {
			return this.addFieldDiff(field?.toString(), difference);
		}

		/**
		 * @description Removes all additional information from this match record
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchRecord clearAdditionalInfo() {
			this.additionalInformation?.clear();
			return this;
		}

		/**
		 * @description Removes all field differences from this match record
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchRecord clearFieldDiffs() {
			this.fieldDiffs?.clear();
			return this;
		}

		/**
		 * @description Sets the match confidence score (0-100)
		 * @param confidence The confidence score as a percentage
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchRecord setConfidence(Decimal confidence) {
			this.matchConfidence = confidence;
			return this;
		}

		/**
		 * @description Navigates back to the top-level FindDuplicatesResult
		 * @return The FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult toTop() {
			return this.up()?.toTop();
		}

		/**
		 * @description Navigates back to the parent MatchResult
		 * @return The parent MatchResult instance
		 */
		global MockDuplicates.MatchResult up() {
			return this.parent;
		}
	}

	/** @description A mock matching rule's result, with its matching records and errors */
	global class MatchResult extends Duplicates.MatchResult {
		/** @description The object the rule matches, which addRecord() uses by default */
		private transient SObjectType objectType;
		/** @description The duplicate rule result this belongs to, for up() */
		private transient MockDuplicates.DuplicateResult parent;

		/**
		 * @description Starts with a mock engine and rule name, and no records or errors
		 * @param parent The parent DuplicateResult instance
		 * @param objectType The SObjectType for the match result
		 */
		global MatchResult(MockDuplicates.DuplicateResult parent, SObjectType objectType) {
			super(null);
			this.entityType = objectType?.toString();
			this.errors = new List<Database.Error>{};
			this.matchRecords = new List<Duplicates.MatchRecord>{};
			this.objectType = objectType;
			this.parent = parent;
			this.setMatchEngine('MockMatchEngine');
			this.setRuleName('Mock_' + this.entityType + '_Match_Rule_v1_0');
		}

		/**
		 * @description Adds an error to this match result
		 * @param error The exception to convert to a Database.Error
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult addError(Exception error) {
			Database.Error databaseError = new MockError(error)?.toDatabaseError();
			this.errors?.add(databaseError);
			return this;
		}

		/**
		 * @description Adds a generic HandledException error to this match result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult addError() {
			Exception error = new System.HandledException();
			return this.addError(error);
		}

		/**
		 * @description Adds a matched record to this match result
		 * @param record The SObject that was matched
		 * @return The created MatchRecord instance for method chaining
		 */
		global MockDuplicates.MatchRecord addRecord(SObject record) {
			MockDuplicates.MatchRecord matchRecord = new MockDuplicates.MatchRecord(this, record);
			this.matchRecords?.add(matchRecord);
			return matchRecord;
		}

		/**
		 * @description Adds a matched record using a generated mock SObject
		 * @return The created MatchRecord instance for method chaining
		 */
		global MockDuplicates.MatchRecord addRecord() {
			SObject record = new MockRecord(this.objectType)?.withId()?.toSObject();
			return this.addRecord(record);
		}

		/**
		 * @description Removes all errors from this match result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult clearErrors() {
			this.errors?.clear();
			return this;
		}

		/**
		 * @description Removes all matched records from this match result
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult clearRecords() {
			this.matchRecords?.clear();
			return this;
		}

		/**
		 * @description Sets the matching engine name
		 * @param matchEngine The name of the matching engine
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult setMatchEngine(String matchEngine) {
			this.matchEngine = matchEngine;
			return this;
		}

		/**
		 * @description Sets the matching rule name
		 * @param ruleName The name of the matching rule
		 * @return This instance for method chaining
		 */
		global MockDuplicates.MatchResult setRuleName(String ruleName) {
			this.rule = ruleName;
			return this;
		}

		/**
		 * @description Navigates back to the top-level FindDuplicatesResult
		 * @return The FindDuplicatesResult instance
		 */
		global MockDuplicates.FindDuplicatesResult toTop() {
			return this.up()?.up();
		}

		/**
		 * @description Navigates back to the parent DuplicateResult
		 * @return The parent DuplicateResult instance
		 */
		global MockDuplicates.DuplicateResult up() {
			return this.parent;
		}
	}

	/** @description The default simulator: returns the result a test configured for each record's object type */
	global class BaseSimulator implements MockDuplicates.Simulator {
		/** @description The exception every call throws, or null */
		private transient Exception exceptionToThrow;
		/** @description The result each object type returns, by object API name */
		private transient Map<String, MockDuplicates.FindDuplicatesResult> resultsByType;

		/** @description Private, so callers get one through MockDatabase.Duplicates.setMock() */
		private BaseSimulator() {
			this.resultsByType = new Map<String, MockDuplicates.FindDuplicatesResult>{};
		}

		/**
		 * @description Retrieves the configured FindDuplicatesResult for an object type
		 * Every record of the type gets this same result
		 * @param objectApiName The API name of the SObject type
		 * @return The configured FindDuplicatesResult, or null if not configured
		 */
		global MockDuplicates.FindDuplicatesResult get(String objectApiName) {
			return this.resultsByType?.get(objectApiName);
		}

		/**
		 * @description Retrieves the configured FindDuplicatesResult for an object type
		 * @param objectType The SObjectType
		 * @return The configured FindDuplicatesResult, or null if not configured
		 */
		global MockDuplicates.FindDuplicatesResult get(SObjectType objectType) {
			String objectApiName = objectType?.toString();
			return this.get(objectApiName);
		}

		/**
		 * @description Configures the simulator to throw an exception
		 * @param error The exception to throw during simulation
		 * @return This instance for method chaining
		 */
		global MockDuplicates.BaseSimulator withException(Exception error) {
			this.exceptionToThrow = error;
			return this;
		}

		/**
		 * @description Configures the simulator to throw a generic HandledException
		 * @return This instance for method chaining
		 */
		global MockDuplicates.BaseSimulator withException() {
			Exception error = new System.HandledException();
			return this.withException(error);
		}

		/**
		 * @description Configures and returns a FindDuplicatesResult for an object type
		 * @param objectType The SObjectType to configure results for
		 * @return The type's result, reused if the type already has one
		 */
		global MockDuplicates.FindDuplicatesResult withResults(SObjectType objectType) {
			String objectApiName = objectType?.toString();
			MockDuplicates.FindDuplicatesResult result = this.get(objectApiName) ??
				new MockDuplicates.FindDuplicatesResult(objectType);
			this.resultsByType?.put(objectApiName, result);
			return result;
		}

		/**
		 * @description Simulates duplicate detection for a record
		 * @param record The record to check for duplicates
		 * @return The configured FindDuplicatesResult, or throws an exception if configured
		 */
		public MockDuplicates.FindDuplicatesResult simulate(SObject record) {
			if (this.exceptionToThrow != null) {
				Exception error = this.exceptionToThrow;
				throw error;
			} else {
				SObjectType objectType = record?.getSObjectType();
				return this.get(objectType) ?? new MockDuplicates.FindDuplicatesResult(objectType);
			}
		}
	}

	/**
	 * @description Names the DuplicateResult's allowSave Boolean
	 * ALLOW means records can be saved despite duplicates, BLOCK prevents saving
	 */
	global enum SaveBehavior {
		ALLOW,
		BLOCK
	}

	/** @description Implement it to give tests custom duplicate detection logic, then pass it to setMock */
	global interface Simulator {
		/**
		 * @description Simulates duplicate detection for a given record
		 * @param record The SObject record to check for duplicates
		 * @return The FindDuplicatesResult containing simulated duplicate detection results
		 */
		MockDuplicates.FindDuplicatesResult simulate(SObject record);
	}

	/** @description The duplicate detection share of MockDatabase: the simulator that each check asks */
	global class State {
		/** @description The simulator that decides each record's result; a BaseSimulator unless a test sets its own */
		global MockDuplicates.Simulator simulator { get; private set; }

		/** @description Private, since callers read the current one from MockDatabase.Duplicates */
		@TestVisible
		private State() {
			this.setMock();
		}

		/**
		 * @description Sets a custom simulator to control duplicate detection behavior in tests
		 * @param simulator The custom simulator implementation
		 * @return The configured simulator instance
		 */
		global MockDuplicates.Simulator setMock(MockDuplicates.Simulator simulator) {
			this.simulator = simulator;
			return simulator;
		}

		/**
		 * @description Returns the current BaseSimulator, or installs a new one in place of any other simulator
		 * @return The BaseSimulator instance
		 */
		global MockDuplicates.BaseSimulator setMock() {
			if (this.simulator instanceof MockDuplicates.BaseSimulator) {
				// Keeps the results a test already configured on it
				return (MockDuplicates.BaseSimulator) this.simulator;
			} else {
				MockDuplicates.Simulator baseSimulator = new MockDuplicates.BaseSimulator();
				return (MockDuplicates.BaseSimulator) this.setMock(baseSimulator);
			}
		}
	}

	// **** PRIVATE **** //
	/** @description A findDuplicates call that asks the simulator, after the checks Datacloud makes */
	private class Request extends Duplicates.Request {
		/** @description The object types seen so far, since Datacloud rejects a call that mixes them */
		private transient Set<String> uniqueSObjectTypes;

		/**
		 * @description Holds the records until process runs
		 * @param records The records to check for duplicates
		 */
		private Request(List<SObject> records) {
			super(records);
			this.uniqueSObjectTypes = new Set<String>{};
		}

		/**
		 * @description Checks the records the way Datacloud does, then simulates each one's result
		 * @return One result per record
		 * @throws System.HandledException When Datacloud would reject the records
		 */
		public override List<Duplicates.FindDuplicatesResult> process() {
			this.validateInputSize(this.records);
			return this.simulateResults();
		}

		/**
		 * @description Asks the simulator for each record's result
		 * @return One result per record
		 * @throws System.HandledException When the records mix object types
		 */
		private List<Duplicates.FindDuplicatesResult> simulateResults() {
			List<Duplicates.FindDuplicatesResult> results = new List<Duplicates.FindDuplicatesResult>{};
			for (SObject record : this.records) {
				Duplicates.FindDuplicatesResult result = this.simulateResult(record);
				results?.add(result);
			}
			return results;
		}

		/**
		 * @description Asks the simulator for one record's result, once its object type passes the mixed-types check
		 * @param record The record to check for duplicates
		 * @return The record's simulated result
		 * @throws System.HandledException When the record's type differs from an earlier record's
		 */
		private Duplicates.FindDuplicatesResult simulateResult(SObject record) {
			this.validateSObjectTypes(record);
			return MockDatabase.Duplicates?.simulator?.simulate(record);
		}

		/**
		 * @description Mimics Datacloud, which accepts 1 to 50 records
		 * @param records The records to check
		 * @throws System.HandledException When there are no records, or more than 50
		 */
		private void validateInputSize(List<SObject> records) {
			// https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_Datacloud_FindDuplicatesResult.htm
			Integer size = records?.size() ?? 0;
			if (size == 0) {
				String message = 'The list of records to check is null or empty.';
				System.HandledException error = new System.HandledException(message);
				throw error;
			} else if (size > 50) {
				String message = 'The number of records to check is greater than the permitted batch size.';
				System.HandledException error = new System.HandledException(message);
				throw error;
			}
		}

		/**
		 * @description Mimics Datacloud, which rejects a call that mixes object types
		 * @param record The next record
		 * @throws System.HandledException When the record's type differs from an earlier record's
		 */
		private void validateSObjectTypes(SObject record) {
			// https://developer.salesforce.com/docs/atlas.en-us.apexref.meta/apexref/apex_class_Datacloud_FindDuplicatesResult.htm
			String objectApiName = record?.getSObjectType()?.toString();
			this.uniqueSObjectTypes?.add(objectApiName);
			Integer size = this.uniqueSObjectTypes?.size() ?? 0;
			if (size > 1) {
				String message = 'The list of records to check contains more than one type of record.';
				System.HandledException error = new System.HandledException(message);
				throw error;
			}
		}
	}
}
