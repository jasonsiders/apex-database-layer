/** @description Records DML instead of running it, and fails it on demand, so tests check DML without the database */
@IsTest
global class MockDml extends Dml {
	// **** CONSTANTS **** //
	/** @description The platform gives each published event a unique value in this field, in place of an Id */
	private static final String EVENT_UUID_FIELD;
	/** @description The error for each operation that needs a record Id, keyed by operation */
	private static final Map<Dml.Operation, String> MISSING_ID_ERRORS;
	/** @description Reaches MockDatabase's statics, which the deprecated MockDatabase property hides inside MockDml */
	private static final MockDatabase REGISTRY;

	// **** MEMBERS **** //
	/**
	 * @description Deprecated: use the histories in `MockDatabase.Dml` instead; it will be removed in v5.0.0
	 * Every simulated DML operation; eraseAllHistories and rollbacks replace it
	 */
	global static MockDml.Database MockDatabase {
		get {
			return MockDml.state?.histories;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.FAILURES` instead, which this returns; it will be removed in v5.0.0
	 * Checked against every record in order; the first one that returns an error fails the record
	 */
	global static final List<MockDml.ConditionalFailure> FAILURES {
		get {
			return MockDml.state?.FAILURES;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.SAVEPOINTS` instead, which this returns; it will be removed in v5.0.0
	 * Every savepoint set in this transaction, so tests can check which were released or rolled back
	 */
	global static final MockDml.SavepointHistory SAVEPOINTS {
		get {
			return MockDml.state?.SAVEPOINTS;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.CONVERTED` instead, which this returns; it will be removed in v5.0.0
	 * Lead conversions in the current MockDatabase
	 */
	global static final MockDml.RecordHistory CONVERTED {
		get {
			return MockDml.state?.CONVERTED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.DELETED` instead, which this returns; it will be removed in v5.0.0
	 * Deletes in the current MockDatabase
	 */
	global static final MockDml.RecordHistory DELETED {
		get {
			return MockDml.state?.DELETED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.INSERTED` instead, which this returns; it will be removed in v5.0.0
	 * Inserts in the current MockDatabase
	 */
	global static final MockDml.RecordHistory INSERTED {
		get {
			return MockDml.state?.INSERTED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.PUBLISHED` instead, which this returns; it will be removed in v5.0.0
	 * Platform event publishes in the current MockDatabase
	 */
	global static MockDml.PlatformEventHistory PUBLISHED {
		get {
			return MockDml.state?.PUBLISHED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.PURGED` instead, which this returns; it will be removed in v5.0.0
	 * Recycle bin purges in the current MockDatabase
	 */
	global static final MockDml.RecordHistory PURGED {
		get {
			return MockDml.state?.PURGED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.UNDELETED` instead, which this returns; it will be removed in v5.0.0
	 * Undeletes in the current MockDatabase
	 */
	global static final MockDml.RecordHistory UNDELETED {
		get {
			return MockDml.state?.UNDELETED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.UPDATED` instead, which this returns; it will be removed in v5.0.0
	 * Updates in the current MockDatabase
	 */
	global static final MockDml.RecordHistory UPDATED {
		get {
			return MockDml.state?.UPDATED;
		}
	}
	/**
	 * @description Deprecated: use `MockDatabase.Dml.UPSERTED` instead, which this returns; it will be removed in v5.0.0
	 * Upserts in the current MockDatabase
	 */
	global static final MockDml.RecordHistory UPSERTED {
		get {
			return MockDml.state?.UPSERTED;
		}
	}
	/**
	 * @description The DML state in MockDatabase, reached through an instance
	 * Inside MockDml, the deprecated MockDatabase property hides the MockDatabase class's statics until v5.0.0
	 */
	private static MockDml.State state {
		get {
			return MockDml.REGISTRY?.getDmlState();
		}
	}

	static {
		EVENT_UUID_FIELD = 'EventUuid';
		REGISTRY = new MockDatabase();
		// Copies the platform's update error. For the others, the platform throws a non-DML exception instead
		MISSING_ID_ERRORS = new Map<Dml.Operation, String>{
			Dml.Operation.DO_DELETE => 'Id not specified in a delete call',
			Dml.Operation.DO_PURGE => 'Id not specified in an emptyRecycleBin call',
			Dml.Operation.DO_UNDELETE => 'Id not specified in an undelete call',
			Dml.Operation.DO_UPDATE => 'Id not specified in an update call'
		};
	}

	// **** PUBLIC **** //
	/**
	 * @description Built by DatabaseLayer.Dml once mocks are enabled
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockDml(DatabaseLayer factory) {
		super(factory);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Dml.eraseAllHistories()` instead, which this calls; it will be removed in v5.0.0
	 * Resets all DML operation histories to their original state, and turns resetOnRollback back on
	 */
	global static void eraseAllHistories() {
		MockDml.state?.eraseAllHistories();
		MockDml.state.resetOnRollback = true;
	}

	/**
	 * @description Deprecated: use `MockDatabase.Dml.shouldFail()` instead, which this calls; it will be removed in v5.0.0
	 * Replaces any other failures, so every DML operation fails
	 */
	global static void shouldFail() {
		MockDml.state?.shouldFail();
	}

	/**
	 * @description Deprecated: use `MockDatabase.Dml.shouldFailIf()` instead, which this calls; it will be removed in v5.0.0
	 * Adds a conditional failure rule to the mock DML operations
	 * @param failure The conditional failure implementation that determines when operations should fail
	 */
	global static void shouldFailIf(MockDml.ConditionalFailure failure) {
		MockDml.state?.shouldFailIf(failure);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Dml.shouldSucceed()` instead, which this calls; it will be removed in v5.0.0
	 * Clears all failure conditions, allowing all DML operations to succeed
	 */
	global static void shouldSucceed() {
		MockDml.state?.shouldSucceed();
	}

	/**
	 * @description Builds a request that records the operation instead of running it
	 * @param operation The DML operation to simulate
	 * @param records The records to operate on
	 * @return A MockDml.Request for the operation
	 */
	public override Dml.Request initRequest(Dml.Operation operation, List<Object> records) {
		return new MockDml.Request(operation, records);
	}

	/**
	 * @description Releases the real savepoint, then marks the mock one released
	 * @param savepoint The savepoint to release
	 * @throws DatabaseLayer.LimitException If the release would exceed the DML statement limit
	 */
	public override void releaseSavepoint(System.Savepoint savepoint) {
		// The real release goes first, so a DatabaseLayer.LimitException leaves the mock savepoint as it was
		super.releaseSavepoint(savepoint);
		this.recordDmlStatement();
		MockDml.state?.SAVEPOINTS?.get(savepoint)?.release();
	}

	/**
	 * @description Rolls back the real savepoint, then restores the mock state to it
	 * @param savepoint The savepoint to roll back to
	 */
	public override void rollback(System.Savepoint savepoint) {
		// The real rollback goes first, so an invalidated savepoint's TypeException leaves the mock state as it was
		super.rollback(savepoint);
		this.recordDmlStatement();
		MockDml.state?.SAVEPOINTS?.get(savepoint)?.rollback();
	}

	/**
	 * @description Sets a real savepoint, and registers a mock one
	 * The mock savepoint copies the mock state that each resetOnRollback flag covers
	 * @return The real savepoint
	 */
	public override System.Savepoint setSavepoint() {
		System.Savepoint savepoint = super.setSavepoint();
		this.recordDmlStatement();
		MockDml.state?.SAVEPOINTS?.add(savepoint);
		return savepoint;
	}

	/** @description Implement this to fail only some records, ex: by operation or field value */
	global interface ConditionalFailure {
		/**
		 * @description Determines whether a DML operation should fail for a specific record
		 * @param operation The DML operation being performed
		 * @param record The record being processed
		 * @return Exception to throw if operation should fail, null if it should succeed
		 */
		Exception checkFailure(Dml.Operation operation, SObject record);
	}

	/**
	 * @description Deprecated: use the histories in `MockDatabase.Dml` instead; it will be removed in v5.0.0
	 * Each DML operation's history, which savepoints snapshot and rollbacks restore
	 */
	global class Database {
		/**
		 * @description Deprecated: use `MockDatabase.Dml.resetOnRollback` instead, which this reads and sets; it will be removed in v5.0.0
		 * True by default, so a rollback restores the mock database like a real one; transient, so snapshots skip it
		 */
		global transient Boolean resetOnRollback {
			get {
				return MockDml.state?.resetOnRollback;
			}
			set {
				MockDml.state.resetOnRollback = value;
			}
		}
		/** @description History of lead conversion operations */
		global MockDml.RecordHistory converted { get; private set; }
		/** @description History of delete operations */
		global MockDml.RecordHistory deleted { get; private set; }
		/** @description History of insert operations */
		global MockDml.RecordHistory inserted { get; private set; }
		/** @description History of platform event publish operations */
		global MockDml.PlatformEventHistory published { get; private set; }
		/** @description History of recycle bin purge operations */
		global MockDml.RecordHistory purged { get; private set; }
		/** @description History of undelete operations */
		global MockDml.RecordHistory undeleted { get; private set; }
		/** @description History of update operations */
		global MockDml.RecordHistory updated { get; private set; }
		/** @description History of upsert operations */
		global MockDml.RecordHistory upserted { get; private set; }

		/** @description Private, since only MockDml.State builds one */
		private Database() {
			this.converted = new MockDml.RecordHistory(Dml.Operation.DO_CONVERT);
			this.deleted = new MockDml.RecordHistory(Dml.Operation.DO_DELETE);
			this.inserted = new MockDml.RecordHistory(Dml.Operation.DO_INSERT);
			this.published = new MockDml.PlatformEventHistory();
			this.purged = new MockDml.RecordHistory(Dml.Operation.DO_PURGE);
			this.undeleted = new MockDml.RecordHistory(Dml.Operation.DO_UNDELETE);
			this.updated = new MockDml.RecordHistory(Dml.Operation.DO_UPDATE);
			this.upserted = new MockDml.RecordHistory(Dml.Operation.DO_UPSERT);
		}

		/**
		 * @description Deep copies through JSON, which can be slow for large histories
		 * Set MockDatabase.Dml.resetOnRollback to false to skip the snapshot each savepoint takes
		 * @return A deep copy of the current database state
		 */
		global Database snapshot() {
			String serialized = JSON.serialize(this);
			return (MockDml.Database) JSON.deserialize(serialized, MockDml.Database.class);
		}
	}

	/** @description Records one DML operation's records, so tests can assert on what was processed */
	global abstract class History {
		/** @description The DML operation this history records */
		protected Dml.Operation operation;
		/** @description Processed records, keyed by SObject API name, then by Id or UUID */
		protected Map<String, Map<String, SObject>> recordMap;

		/**
		 * @description Starts an empty history for the operation
		 * @param operation The DML operation this history records
		 */
		protected History(Dml.Operation operation) {
			this.operation = operation;
			this.recordMap = new Map<String, Map<String, SObject>>{};
		}

		/**
		 * @description Adds a record to the internal record map for tracking
		 * @param record The record to add
		 * @param recordsByIdOrUuid The map to add the record to
		 */
		global abstract void addRecordToMap(SObject record, Map<String, Object> recordsByIdOrUuid);

		/**
		 * @description Sets or generates an ID for the record
		 * @param record The record to set ID for
		 * @return The record with ID set
		 */
		global abstract SObject setRecordId(SObject record);

		/**
		 * @description Retrieves all records processed by the current operation, grouped by SObjectType
		 * @return Map of SObjectType to List of processed records
		 */
		global Map<SObjectType, List<SObject>> getAll() {
			Map<SObjectType, List<SObject>> allRecords = new Map<SObjectType, List<SObject>>{};
			for (String objectApiName : this.recordMap?.keySet()) {
				this.addObjectRecords(allRecords, objectApiName);
			}
			return allRecords;
		}

		/**
		 * @description Retrieves all records of the specified SObjectType
		 * @param objectType The SObjectType to retrieve records for
		 * @return List of records for the specified type
		 */
		global List<SObject> getRecords(SObjectType objectType) {
			return this.getRecordMap(objectType)?.values();
		}

		/**
		 * @description Takes the SObjectType too, since a platform event's UUID, unlike an Id, doesn't encode it
		 * @param objectType The SObjectType of the record
		 * @param idOrUuid The record ID or UUID (for platform events)
		 * @return The matching record or null if not found
		 */
		global SObject get(SObjectType objectType, String idOrUuid) {
			return this.getRecordMap(objectType)?.get(idOrUuid);
		}

		/**
		 * @description Retrieves a specific record by ID
		 * @param recordId The record ID to retrieve
		 * @return The matching record or null if not found
		 */
		global SObject get(Id recordId) {
			SObjectType objectType = recordId?.getSObjectType();
			return this.get(objectType, recordId);
		}

		/**
		 * @description Retrieves a specific record by SObject reference
		 * @param record The SObject to find (uses its Id)
		 * @return The matching record or null if not found
		 */
		global SObject get(SObject record) {
			return this.get(record?.Id);
		}

		/**
		 * @description Checks if a record was processed for DML by SObjectType and ID/UUID
		 * @param objectType The SObjectType of the record
		 * @param idOrUuid The record ID or UUID
		 * @return True if the record was processed, false otherwise
		 */
		global Boolean wasProcessed(SObjectType objectType, String idOrUuid) {
			return this.get(objectType, idOrUuid) != null;
		}

		/**
		 * @description Checks if a record was processed for DML by ID
		 * @param recordId The record ID to check
		 * @return True if the record was processed, false otherwise
		 */
		global Boolean wasProcessed(Id recordId) {
			SObjectType objectType = recordId?.getSObjectType();
			return this.wasProcessed(objectType, recordId);
		}

		/**
		 * @description Checks if a record was processed for DML by SObject reference
		 * @param record The SObject to check (uses its Id)
		 * @return True if the record was processed, false otherwise
		 */
		global Boolean wasProcessed(SObject record) {
			return this.wasProcessed(record?.Id);
		}

		/**
		 * @description Removes a record, to undo a simulated operation that a later failure cancels
		 * @param record The record to remove
		 */
		protected void deregisterDml(SObject record) {
			SObjectType objectType = record?.getSObjectType();
			Map<String, Object> recordsByIdOrUuid = this.getRecordMap(objectType);
			recordsByIdOrUuid?.remove(record?.Id);
		}

		/**
		 * @description Exposes the operation to MockDml.Request, which simulates it
		 * @return The DML operation this history records
		 */
		protected Dml.Operation getOperation() {
			return this.operation;
		}

		/**
		 * @description Returns an empty map for a type with no records, so callers needn't check for null
		 * @param objectType The SObjectType whose records to return
		 * @return The type's records, keyed by Id or UUID
		 */
		protected Map<String, SObject> getRecordMap(SObjectType objectType) {
			String objectApiName = objectType?.toString();
			return this.recordMap?.get(objectApiName) ?? new Map<String, SObject>{};
		}

		/**
		 * @description Throws or returns a failed result, as the platform does for the same allOrNone value
		 * @param record The record that failed
		 * @param error The record's failure
		 * @param allOrNone Whether the failure should throw a DmlException instead of returning a failed result
		 * @return A failed MockDml.Result for the record
		 * @throws System.DmlException If allOrNone is true
		 */
		protected MockDml.Result handleDmlError(SObject record, Exception error, Boolean allOrNone) {
			MockError dmlError = new MockError(error);
			if (allOrNone == true) {
				System.DmlException dmlException = dmlError?.toDmlException();
				throw dmlException;
			} else if (this.operation == Dml.Operation.DO_CONVERT) {
				Lead lead = (Lead) record;
				return new MockDml.LeadConvertResult(lead)?.addError(dmlError);
			} else if (this.operation == Dml.Operation.DO_INSERT) {
				// A failed insert's Database.SaveResult has no Id
				return new MockDml.RecordResult(record)?.clearId()?.addError(dmlError);
			} else {
				return new MockDml.RecordResult(record)?.addError(dmlError);
			}
		}

		/**
		 * @description Stores the record by type and Id, so tests can look it up for asserts
		 * @param record The record to register
		 * @return A successful MockDml.Result for the record
		 */
		protected MockDml.Result registerDml(SObject record) {
			Boolean isNew = record?.Id == null;
			SObject registered = this.setRecordId(record);
			this.storeRecord(registered);
			return this.initResult(registered, isNew);
		}

		/**
		 * @description Adds one object's records to the map that getAll returns
		 * @param allRecords The records found so far, keyed by SObjectType
		 * @param objectApiName The API name of the object whose records to add
		 */
		private void addObjectRecords(Map<SObjectType, List<SObject>> allRecords, String objectApiName) {
			SObjectType objectType = ((SObject) Type.forName(objectApiName)?.newInstance())?.getSObjectType();
			List<SObject> records = this.getRecords(objectType);
			allRecords?.put(objectType, records);
		}

		/**
		 * @description Only Database.UpsertResult reports whether the record was created
		 * The other result types reject that extra field when deserialized
		 * @param record The registered record
		 * @param isNew Whether the record had no Id before it was registered
		 * @return A successful MockDml.Result for the record
		 */
		private MockDml.Result initResult(SObject record, Boolean isNew) {
			Boolean isUpsert = this.operation == Dml.Operation.DO_UPSERT;
			return isUpsert ? new MockDml.UpsertResult(record, isNew) : new MockDml.RecordResult(record);
		}

		/**
		 * @description Stores the record by object API name, then by Id or UUID, where get and getRecords find it
		 * @param record The record to store, with its Id or UUID set
		 */
		private void storeRecord(SObject record) {
			SObjectType objectType = record?.getSObjectType();
			String objectApiName = objectType?.toString();
			Map<String, SObject> recordsByIdOrUuid = this.getRecordMap(objectType);
			this.addRecordToMap(record, recordsByIdOrUuid);
			this.recordMap?.put(objectApiName, recordsByIdOrUuid);
		}
	}

	/** @description Simulates each DML operation against the mock database, with the platform's checks and results */
	public class Request extends Dml.Request {
		/**
		 * @description Private, since only MockDml.initRequest builds one
		 * @param operation The DML operation to simulate
		 * @param records The records to operate on
		 */
		private Request(Dml.Operation operation, List<Object> records) {
			super(operation, records);
			this.isMockDml = true;
		}

		/**
		 * @description Checks the limits, then records the costs, since a simulated DML operation spends no real limits
		 * @throws DatabaseLayer.LimitException When the operation would exceed a limit
		 */
		protected override void checkLimits() {
			super.checkLimits();
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getLimitCosts();
			DatabaseLayerLimits.record(costs);
		}

		/**
		 * @description Simulates converting each lead
		 * Like the platform, an allOrNone failure also undoes the leads converted before the failing one
		 * @return A Database.LeadConvertResult for each lead, in the same order as the leads
		 * @throws System.DmlException If allOrNone is true and any lead fails
		 */
		protected override List<Database.LeadConvertResult> doConvert() {
			List<MockDml.Result> mockResults = new List<MockDml.Result>{};
			try {
				this.addConversionResults(mockResults);
			} catch (System.DmlException error) {
				// The failing lead already undid its own records; every earlier result is a success
				this.undoConversions(mockResults);
				throw error;
			}
			return this.toConvertResults(mockResults);
		}

		/**
		 * @description Simulates deleting each record, and runs the async callback for an async delete
		 * @return A Database.DeleteResult for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		protected override List<Database.DeleteResult> doDelete() {
			List<MockDml.Result> mockResults = this.generateMockResults(MockDml.state?.DELETED, this.allOrNone);
			List<Database.DeleteResult> results = this.toDeleteResults(mockResults);
			this.runDeleteCallbackIfAsync(results);
			return results;
		}

		/**
		 * @description Simulates inserting each record, and runs the async callback for an async insert
		 * @return A Database.SaveResult for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		protected override List<Database.SaveResult> doInsert() {
			List<MockDml.Result> mockResults = this.generateMockResults(
				MockDml.state?.INSERTED,
				this.options?.OptAllOrNone
			);
			List<Database.SaveResult> results = this.toSaveResults(mockResults);
			this.runSaveCallbackIfAsync(results);
			return results;
		}

		/**
		 * @description Simulates publishing each event, never with allOrNone, since EventBus.publish has no such option
		 * @return A Database.SaveResult for each event, in the same order as the events
		 */
		protected override List<Database.SaveResult> doPublish() {
			List<MockDml.Result> mockResults = this.generateMockResults(MockDml.state?.PUBLISHED, false);
			return this.toSaveResults(mockResults);
		}

		/**
		 * @description Simulates undeleting each record
		 * @return A Database.UndeleteResult for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		protected override List<Database.UndeleteResult> doUndelete() {
			List<MockDml.Result> mockResults = this.generateMockResults(MockDml.state?.UNDELETED, this.allOrNone);
			return this.toUndeleteResults(mockResults);
		}

		/**
		 * @description Simulates updating each record, and runs the async callback for an async update
		 * @return A Database.SaveResult for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		protected override List<Database.SaveResult> doUpdate() {
			List<MockDml.Result> mockResults = this.generateMockResults(
				MockDml.state?.UPDATED,
				this.options?.OptAllOrNone
			);
			List<Database.SaveResult> results = this.toSaveResults(mockResults);
			this.runSaveCallbackIfAsync(results);
			return results;
		}

		/**
		 * @description Simulates upserting each record, which assigns an Id to each new one
		 * @return A Database.UpsertResult for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		protected override List<Database.UpsertResult> doUpsert() {
			List<MockDml.Result> mockResults = this.generateMockResults(MockDml.state?.UPSERTED, this.allOrNone);
			return this.toUpsertResults(mockResults);
		}

		/**
		 * @description Simulates purging each record, always allOrNone, since Database.emptyRecycleBin has no option
		 * @return A Database.EmptyRecycleBinResult for each record, in the same order as the records
		 * @throws System.DmlException If any record fails
		 */
		protected override List<Database.EmptyRecycleBinResult> emptyRecycleBin() {
			List<MockDml.Result> mockResults = this.generateMockResults(MockDml.state?.PURGED, true);
			return this.toEmptyRecycleBinResults(mockResults);
		}

		/**
		 * @description Adds each result as it goes, so after a failure the caller still has the results before it
		 * @param mockResults The list to add each lead's result to, in the same order as the leads
		 * @throws System.DmlException If allOrNone is true and any lead fails
		 */
		private void addConversionResults(List<MockDml.Result> mockResults) {
			for (Database.LeadConvert leadToConvert : this.leadsToConvert) {
				MockDml.Result result = this.generateMockResult(leadToConvert, this.options?.OptAllOrNone);
				mockResults?.add(result);
			}
		}

		/**
		 * @description Checks the record's Id, then runs every ConditionalFailure in MockDatabase.Dml.FAILURES against it
		 * @param operation The DML operation being performed
		 * @param record The record being processed
		 * @throws Exception The first error found, if the record should fail
		 */
		private void checkFailures(Dml.Operation operation, SObject record) {
			this.validateRecordId(operation, record);
			for (MockDml.ConditionalFailure failure : MockDml.state?.FAILURES) {
				this.throwConditionalFailure(failure, operation, record);
			}
		}

		/**
		 * @description Throws the error the failure returns for the record, if any
		 * @param failure The ConditionalFailure to run
		 * @param operation The DML operation being performed
		 * @param record The record being processed
		 * @throws Exception The failure's error, if it returns one
		 */
		private void throwConditionalFailure(
			MockDml.ConditionalFailure failure,
			Dml.Operation operation,
			SObject record
		) {
			Exception error = failure?.checkFailure(operation, record);
			if (error != null) {
				throw error;
			}
		}

		/**
		 * @description Checks and registers one record, for a lead conversion's lead and related records
		 * @param history The MockDml.History that registers the simulated operation
		 * @param record The record being processed
		 * @param allOrNone Whether a failure should throw a DmlException instead of returning a failed result
		 * @return The record's MockDml.Result, which callers convert to a Database result through JSON
		 * @throws System.DmlException If allOrNone is true and the record fails
		 */
		private MockDml.Result generateMockResult(MockDml.History history, SObject record, Boolean allOrNone) {
			try {
				Dml.Operation operation = history?.getOperation();
				this.checkFailures(operation, record);
				return history?.registerDml(record);
			} catch (System.DmlException error) {
				return history?.handleDmlError(record, error, allOrNone);
			}
		}

		/**
		 * @description Simulates the current operation against each of the request's records
		 * Like the platform, it checks every record first, so an allOrNone failure registers nothing and assigns no Ids
		 * @param history The MockDml.History that registers the simulated operation
		 * @param allOrNone Whether a failed record should throw a DmlException instead of returning a failed result
		 * @return A MockDml.Result for each record, in the same order as the records
		 * @throws System.DmlException If allOrNone is true and any record fails
		 */
		private List<MockDml.Result> generateMockResults(MockDml.History history, Boolean allOrNone) {
			List<System.DmlException> failures = this.findFailures(history?.getOperation());
			this.throwFirstFailureIfAllOrNone(failures, allOrNone);
			return this.buildMockResults(history, failures);
		}

		/**
		 * @description Registers each record that passed its checks, and builds a failed result for each that didn't
		 * @param history The MockDml.History that registers the simulated operation
		 * @param failures Each record's DmlException, or null where it passed, in the same order as the records
		 * @return A MockDml.Result for each record, in the same order as the records
		 */
		private List<MockDml.Result> buildMockResults(MockDml.History history, List<System.DmlException> failures) {
			List<MockDml.Result> mockResults = new List<MockDml.Result>{};
			for (Integer index = 0; index < this.records?.size(); index++) {
				MockDml.Result result = this.buildMockResult(history, this.records?.get(index), failures?.get(index));
				mockResults?.add(result);
			}
			return mockResults;
		}

		/**
		 * @description Registers a record that passed its checks, or builds a failed result for one that didn't
		 * @param history The MockDml.History that registers the simulated operation
		 * @param record The record being processed
		 * @param failure The record's failure, or null if it passed
		 * @return The record's MockDml.Result
		 */
		private MockDml.Result buildMockResult(MockDml.History history, SObject record, System.DmlException failure) {
			// Never throws: allOrNone failures are thrown before any record is registered
			return (failure == null) ? history?.registerDml(record) : history?.handleDmlError(record, failure, false);
		}

		/**
		 * @description Checks a record without registering it
		 * @param operation The DML operation being performed
		 * @param record The record being processed
		 * @return The record's DmlException, or null if it passes
		 */
		private System.DmlException findFailure(Dml.Operation operation, SObject record) {
			try {
				this.checkFailures(operation, record);
				return null;
			} catch (System.DmlException error) {
				return error;
			}
		}

		/**
		 * @description Checks each of the request's records without registering any
		 * @param operation The DML operation being performed
		 * @return Each record's DmlException, or null where it passes, in the same order as the records
		 */
		private List<System.DmlException> findFailures(Dml.Operation operation) {
			List<System.DmlException> failures = new List<System.DmlException>{};
			for (SObject record : this.records) {
				System.DmlException failure = this.findFailure(operation, record);
				failures?.add(failure);
			}
			return failures;
		}

		/**
		 * @description Simulates converting a lead, which creates the account, contact and opportunity it isn't given
		 * Like the platform, a failure undoes the records it created so far
		 * @param leadToConvert The lead conversion's request
		 * @param allOrNone Whether a failure should throw a DmlException instead of returning a failed result
		 * @return The lead conversion's result
		 * @throws System.DmlException If allOrNone is true and the conversion fails
		 */
		private MockDml.LeadConvertResult generateMockResult(Database.LeadConvert leadToConvert, Boolean allOrNone) {
			Lead leadRecord = new Lead(Id = leadToConvert?.getLeadId());
			List<SObject> relatedRecords = this.initRelatedRecords(leadToConvert);
			try {
				return this.simulateConversion(leadToConvert, leadRecord, relatedRecords);
			} catch (System.DmlException error) {
				this.deregisterConversion(leadRecord, relatedRecords);
				return (MockDml.LeadConvertResult) MockDml.state
					?.CONVERTED
					?.handleDmlError(leadRecord, error, allOrNone);
			}
		}

		/**
		 * @description Builds the records a lead conversion links to, with the Ids the request provides
		 * @param leadToConvert The lead conversion's request
		 * @return The account, contact and opportunity; the opportunity is null if the request skips it
		 */
		private List<SObject> initRelatedRecords(Database.LeadConvert leadToConvert) {
			Account accountRecord = new Account(Id = leadToConvert?.getAccountId());
			Contact contactRecord = new Contact(Id = leadToConvert?.getContactId());
			Id opportunityId = leadToConvert?.getOpportunityId();
			Boolean createsOpportunity = leadToConvert?.isDoNotCreateOpportunity() == false;
			Opportunity opportunityRecord = createsOpportunity ? new Opportunity(Id = opportunityId) : null;
			return new List<SObject>{ accountRecord, contactRecord, opportunityRecord };
		}

		/**
		 * @description Uses allOrNone whatever the request's value, so any failure reaches the caller's catch
		 * That catch undoes the whole conversion
		 * @param leadToConvert The lead conversion's request
		 * @param leadRecord The lead being converted
		 * @param relatedRecords The account, contact and opportunity the conversion links to
		 * @return The lead conversion's successful result
		 * @throws System.DmlException If the lead or any related record fails
		 */
		private MockDml.LeadConvertResult simulateConversion(
			Database.LeadConvert leadToConvert,
			Lead leadRecord,
			List<SObject> relatedRecords
		) {
			this.validateConvertedLead(leadToConvert);
			this.simulateInsertsIfNew(relatedRecords);
			MockDml.LeadConvertResult result = new MockDml.LeadConvertResult(leadRecord)?.setIds(relatedRecords);
			Lead convertedLead = this.buildConvertedLead(leadToConvert, result);
			this.generateMockResult(MockDml.state?.CONVERTED, convertedLead, true);
			return result;
		}

		/**
		 * @description Sets the lead's converted fields, which are read-only, so only a MockRecord can set them
		 * @param leadToConvert The lead conversion's request
		 * @param result The lead conversion's result, with the Ids of the records it links to
		 * @return The converted lead
		 */
		private Lead buildConvertedLead(Database.LeadConvert leadToConvert, MockDml.LeadConvertResult result) {
			Lead leadRecord = new Lead(Id = result?.leadid);
			return (Lead) new MockRecord(leadRecord)
				?.setField(Lead.ConvertedAccountId, result?.accountid)
				?.setField(Lead.ConvertedContactId, result?.contactid)
				?.setField(Lead.ConvertedOpportunityId, result?.opportunityid)
				?.setField(Lead.IsConverted, true)
				?.setField(Lead.Status, leadToConvert?.getConvertedStatus())
				?.toSObject();
		}

		/**
		 * @description Undoes a failed lead conversion's records, since some may be registered before the failure
		 * @param leadRecord The lead being converted
		 * @param relatedRecords The account, contact and opportunity the conversion links to
		 */
		private void deregisterConversion(Lead leadRecord, List<SObject> relatedRecords) {
			for (SObject record : relatedRecords) {
				MockDml.state?.INSERTED?.deregisterDml(record);
			}
			MockDml.state?.CONVERTED?.deregisterDml(leadRecord);
		}

		/**
		 * @description Runs the caller's callback for each result, since the platform runs it for async deletes
		 * @param results The delete's results
		 */
		private void runDeleteCallbackIfAsync(List<Database.DeleteResult> results) {
			if (this.isOperationAsync == true) {
				this.runDeleteCallback(results);
			}
		}

		/**
		 * @description Passes each result to the caller's async delete callback
		 * @param results The delete's results
		 */
		private void runDeleteCallback(List<Database.DeleteResult> results) {
			for (Database.DeleteResult result : results) {
				this.asyncDeleteCallback?.processDelete(result);
			}
		}

		/**
		 * @description Runs the caller's callback for each result, as the platform does for async inserts and updates
		 * @param results The insert's or update's results
		 */
		private void runSaveCallbackIfAsync(List<Database.SaveResult> results) {
			if (this.isOperationAsync == true) {
				this.runSaveCallback(results);
			}
		}

		/**
		 * @description Passes each result to the caller's async save callback
		 * @param results The insert's or update's results
		 */
		private void runSaveCallback(List<Database.SaveResult> results) {
			for (Database.SaveResult result : results) {
				this.asyncSaveCallback?.processSave(result);
			}
		}

		/**
		 * @description Simulates inserting the record, which assigns its Id, if it doesn't already have one
		 * @param record The record to insert, or null to skip it
		 */
		private void simulateInsertIfNew(SObject record) {
			if (record != null && record?.Id == null) {
				this.generateMockResult(MockDml.state?.INSERTED, record, true);
			}
		}

		/**
		 * @description Simulates inserting each record that doesn't already have an Id
		 * @param records The records to insert; null entries are skipped
		 */
		private void simulateInsertsIfNew(List<SObject> records) {
			for (SObject record : records) {
				this.simulateInsertIfNew(record);
			}
		}

		/**
		 * @description Throws the first failure, mirroring a DmlException from allOrNone DML
		 * @param failures Each record's DmlException, or null where it passed
		 * @param allOrNone Whether any failure should throw
		 * @throws System.DmlException If allOrNone is true and any record failed
		 */
		private void throwFirstFailureIfAllOrNone(List<System.DmlException> failures, Boolean allOrNone) {
			System.DmlException firstFailure = this.findFirstFailure(failures);
			if (allOrNone == true && firstFailure != null) {
				System.DmlException error = new MockError(firstFailure)?.toDmlException();
				throw error;
			}
		}

		/**
		 * @description Finds the failure the platform would report for allOrNone DML: the first record's that failed
		 * @param failures Each record's DmlException, or null where it passed
		 * @return The first non-null failure, or null if every record passed
		 */
		private System.DmlException findFirstFailure(List<System.DmlException> failures) {
			System.DmlException firstFailure;
			for (System.DmlException failure : failures) {
				firstFailure = firstFailure ?? failure;
			}
			return firstFailure;
		}

		/**
		 * @description Converts through JSON, since Database.LeadConvertResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.LeadConvertResults
		 */
		private List<Database.LeadConvertResult> toConvertResults(List<MockDml.Result> results) {
			Type returnType = List<Database.LeadConvertResult>.class;
			return (List<Database.LeadConvertResult>) this.toDatabaseResults(results, returnType);
		}

		/**
		 * @description Converts through JSON, since Database.EmptyRecycleBinResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.EmptyRecycleBinResults
		 */
		private List<Database.EmptyRecycleBinResult> toEmptyRecycleBinResults(List<MockDml.Result> results) {
			Type returnType = List<Database.EmptyRecycleBinResult>.class;
			return (List<Database.EmptyRecycleBinResult>) this.toDatabaseResults(results, returnType);
		}

		/**
		 * @description Converts through JSON, since Database.DeleteResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.DeleteResults
		 */
		private List<Database.DeleteResult> toDeleteResults(List<MockDml.Result> results) {
			Type returnType = List<Database.DeleteResult>.class;
			return (List<Database.DeleteResult>) this.toDatabaseResults(results, returnType);
		}

		/**
		 * @description Converts through JSON, since Database.SaveResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.SaveResults
		 */
		private List<Database.SaveResult> toSaveResults(List<MockDml.Result> results) {
			Type returnType = List<Database.SaveResult>.class;
			return (List<Database.SaveResult>) this.toDatabaseResults(results, returnType);
		}

		/**
		 * @description Converts through JSON, since Database.UndeleteResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.UndeleteResults
		 */
		private List<Database.UndeleteResult> toUndeleteResults(List<MockDml.Result> results) {
			// Deserializing straight to List<Database.UndeleteResult> always sets success to false
			// Deserializing to an untyped Object first avoids that
			String serialized = JSON.serialize(results);
			Object untyped = JSON.deserializeUntyped(serialized);
			String untypedSerialized = JSON.serialize(untyped);
			Type returnType = List<Database.UndeleteResult>.class;
			return (List<Database.UndeleteResult>) JSON.deserialize(untypedSerialized, returnType);
		}

		/**
		 * @description Converts through JSON, since Database.UpsertResult can't be constructed
		 * @param results The simulated results
		 * @return The results as Database.UpsertResults
		 */
		private List<Database.UpsertResult> toUpsertResults(List<MockDml.Result> results) {
			Type returnType = List<Database.UpsertResult>.class;
			return (List<Database.UpsertResult>) this.toDatabaseResults(results, returnType);
		}

		/**
		 * @description Converts the simulated results to Database results, which can't be constructed, through JSON
		 * @param results The simulated results
		 * @param returnType The type of list to deserialize into, ex: List<Database.SaveResult>
		 * @return The results, as an instance of the return type
		 */
		private Object toDatabaseResults(List<MockDml.Result> results, Type returnType) {
			String serialized = JSON.serialize(results);
			return JSON.deserialize(serialized, returnType);
		}

		/**
		 * @description Undoes a successful lead conversion: the lead's conversion, and the records it created
		 * @param leadToConvert The lead conversion's request
		 * @param result The lead conversion's successful result
		 */
		private void undoConversion(Database.LeadConvert leadToConvert, MockDml.LeadConvertResult result) {
			Lead convertedLead = new Lead(Id = result?.leadid);
			MockDml.state?.CONVERTED?.deregisterDml(convertedLead);
			this.undoInsertIfCreated(leadToConvert?.getAccountId(), result?.accountid);
			this.undoInsertIfCreated(leadToConvert?.getContactId(), result?.contactid);
			this.undoInsertIfCreated(leadToConvert?.getOpportunityId(), result?.opportunityid);
		}

		/**
		 * @description Undoes each successful lead conversion, in the same order as the leads
		 * @param mockResults The successful results of the leads converted so far
		 */
		private void undoConversions(List<MockDml.Result> mockResults) {
			for (Integer index = 0; index < mockResults?.size(); index++) {
				MockDml.LeadConvertResult result = (MockDml.LeadConvertResult) mockResults?.get(index);
				this.undoConversion(this.leadsToConvert?.get(index), result);
			}
		}

		/**
		 * @description Undoes the insert of a lead conversion's related record, if the conversion created it
		 * A conversion only creates the records whose Ids the request didn't provide, and links to the rest
		 * @param providedId The related record's Id from the request, or null if the conversion should create it
		 * @param resultId The related record's Id from the result
		 */
		private void undoInsertIfCreated(Id providedId, Id resultId) {
			if (resultId != providedId) {
				SObject record = resultId?.getSObjectType()?.newSObject(resultId);
				MockDml.state?.INSERTED?.deregisterDml(record);
			}
		}

		/**
		 * @description Mirrors the platform, which rejects an insert of a record that has an Id
		 * It also rejects an update, delete, undelete or purge of a record that doesn't
		 * @param operation The DML operation being performed
		 * @param record The record being processed
		 * @throws System.DmlException If the record's Id doesn't suit the operation
		 */
		private void validateRecordId(Dml.Operation operation, SObject record) {
			Boolean hasId = record?.Id != null;
			String missingIdError = MockDml.MISSING_ID_ERRORS?.get(operation);
			if (operation == Dml.Operation.DO_INSERT && hasId) {
				System.DmlException error = new System.DmlException('cannot specify Id in an insert call');
				throw error;
			} else if (missingIdError != null && hasId == false) {
				System.DmlException error = new System.DmlException(missingIdError);
				throw error;
			}
		}

		/**
		 * @description Mirrors the platform, which rejects a conversion without a lead Id or converted status
		 * @param leadToConvert The lead conversion's request
		 * @throws System.DmlException If the lead Id or converted status is missing
		 */
		private void validateConvertedLead(Database.LeadConvert leadToConvert) {
			if (leadToConvert?.getLeadId() == null) {
				System.DmlException error = new System.DmlException('valid leadId is required');
				throw error;
			} else if (leadToConvert?.getConvertedStatus() == null) {
				System.DmlException error = new System.DmlException('convertedStatus is required');
				throw error;
			}
		}
	}

	/** @description Keys platform events by EventUuid, since the platform doesn't give a published event an Id */
	global virtual class PlatformEventHistory extends MockDml.History {
		/** @description Private, since callers read the current one from MockDatabase.Dml.PUBLISHED */
		private PlatformEventHistory() {
			super(Dml.Operation.DO_PUBLISH);
		}

		/**
		 * @description Keys the event by its EventUuid
		 * @param record The published event
		 * @param eventsByUuid The map to add the event to
		 */
		global override void addRecordToMap(SObject record, Map<String, Object> eventsByUuid) {
			String uuid = this.getUuid(record);
			eventsByUuid?.put(uuid, record);
		}

		/**
		 * @description Sets a random EventUuid, as the platform does on publish; an event's Id isn't writeable
		 * @param record The event being published
		 * @return A copy of the event, with its EventUuid set
		 */
		global override SObject setRecordId(SObject record) {
			Uuid eventUuid = Uuid.randomUuid();
			return new MockRecord(record)?.setField(MockDml.EVENT_UUID_FIELD, eventUuid)?.toSObject();
		}

		/**
		 * @description Reads the event's EventUuid, its key in this history
		 * @param record The published event
		 * @return The event's EventUuid
		 */
		private String getUuid(SObject record) {
			return (String) record?.get(MockDml.EVENT_UUID_FIELD);
		}
	}

	/** @description Keys records by Id, generating one for a record that doesn't have one, as an insert would */
	global virtual class RecordHistory extends MockDml.History {
		/**
		 * @description Private, since callers read the current ones from MockDatabase.Dml
		 * @param operation The DML operation this history records
		 */
		private RecordHistory(Dml.Operation operation) {
			super(operation);
		}

		/**
		 * @description Keys the record by its Id
		 * @param record The processed record
		 * @param recordsById The map to add the record to
		 */
		global override void addRecordToMap(SObject record, Map<String, Object> recordsById) {
			recordsById?.put(record?.Id, record);
		}

		/**
		 * @description Gives a record without an Id a mock one, as an insert would; sets it on the caller's record
		 * @param record The record being processed
		 * @return The same record, with its Id set
		 */
		global override SObject setRecordId(SObject record) {
			SObjectType objectType = record?.getSObjectType();
			record.Id = record?.Id ?? MockRecord.initRecordId(objectType);
			return record;
		}
	}

	/** @description Tracks each savepoint by its index in the transaction, so tests can find a particular one */
	global class SavepointHistory {
		/** @description Each savepoint, keyed by its index in the transaction */
		private Map<Integer, MockDml.Savepoint> savepointsByIndex;

		/** @description Private, since callers read the one in MockDatabase.Dml.SAVEPOINTS */
		private SavepointHistory() {
			this.savepointsByIndex = new Map<Integer, MockDml.Savepoint>{};
		}

		/**
		 * @description Returns all registered MockDml.Savepoints
		 * @return List of all MockDml.Savepoint objects
		 */
		global List<MockDml.Savepoint> getAll() {
			return this.savepointsByIndex?.values();
		}

		/**
		 * @description Retrieves a MockDml.Savepoint by its index
		 * @param index The index of the savepoint to retrieve
		 * @return The MockDml.Savepoint at the specified index
		 */
		global MockDml.Savepoint get(Integer index) {
			return this.savepointsByIndex?.get(index);
		}

		/**
		 * @description Retrieves a System.Savepoint's MockDml.Savepoint wrapper
		 * @param savepoint The System.Savepoint to get the wrapper for
		 * @return The corresponding MockDml.Savepoint wrapper
		 */
		global MockDml.Savepoint get(System.Savepoint savepoint) {
			Integer index = this.getIndexFrom(savepoint);
			return this.get(index);
		}

		/**
		 * @description Wraps a new savepoint in a MockDml.Savepoint, keyed by its index
		 * @param savepoint The savepoint that was just set
		 */
		private void add(System.Savepoint savepoint) {
			Integer index = this.getIndexFrom(savepoint);
			MockDml.Savepoint savepointInfo = new MockDml.Savepoint(savepoint, index);
			this.savepointsByIndex?.put(index, savepointInfo);
		}

		/**
		 * @description A System.Savepoint has no properties, but its toString() is `SavepointValueX`, X being its index
		 * @param savepoint The savepoint to read the index of
		 * @return The savepoint's index in the transaction
		 */
		private Integer getIndexFrom(System.Savepoint savepoint) {
			String digits = savepoint?.toString()?.replaceAll('[^0-9]', '');
			return Integer.valueOf(digits);
		}
	}

	/** @description Tells tests whether a savepoint was released or rolled back, and remembers what to restore */
	global class Savepoint {
		/** @description The index of this savepoint in the transaction */
		global Integer index { get; private set; }
		/** @description The name of this savepoint, as its System.Savepoint's toString() shows it */
		global String name { get; private set; }
		/** @description Whether this savepoint was released */
		global Boolean wasReleased { get; private set; }
		/** @description Whether this savepoint was rolled back */
		global Boolean wasRolledBack { get; private set; }
		/** @description What a rollback to this savepoint restores; null once released */
		private transient MockDatabase.Snapshot snapshot { get; private set; }

		/**
		 * @description Private, since MockDml.SavepointHistory builds one for each savepoint set
		 * @param savepoint The savepoint to wrap
		 * @param index The savepoint's index in the transaction
		 */
		private Savepoint(System.Savepoint savepoint, Integer index) {
			this.index = index;
			this.name = 'SavepointValue' + index;
			this.wasReleased = false;
			this.wasRolledBack = false;
			this.snapshot = new MockDatabase.Snapshot();
		}

		/** @description Drops the snapshot, so a later rollback to this savepoint leaves the mock state as it is */
		private void release() {
			this.wasReleased = true;
			this.snapshot = null;
		}

		/** @description Reverts the mock state to what it was when the Savepoint was generated */
		private void rollback() {
			this.snapshot?.restore();
			this.wasRolledBack = true;
		}
	}

	/** @description The DML share of MockDatabase: each operation's history, the failures, and the savepoints */
	global class State {
		/** @description Checked against every record in order; the first one that returns an error fails the record */
		global List<MockDml.ConditionalFailure> FAILURES { get; private set; }
		/** @description Every savepoint set since the last reset, so tests can check which were released or rolled back */
		global MockDml.SavepointHistory SAVEPOINTS { get; private set; }
		/** @description Lead conversions */
		global MockDml.RecordHistory CONVERTED {
			get {
				return this.histories?.converted;
			}
		}
		/** @description Deletes */
		global MockDml.RecordHistory DELETED {
			get {
				return this.histories?.deleted;
			}
		}
		/** @description Inserts */
		global MockDml.RecordHistory INSERTED {
			get {
				return this.histories?.inserted;
			}
		}
		/** @description Platform event publishes */
		global MockDml.PlatformEventHistory PUBLISHED {
			get {
				return this.histories?.published;
			}
		}
		/** @description Recycle bin purges */
		global MockDml.RecordHistory PURGED {
			get {
				return this.histories?.purged;
			}
		}
		/** @description Undeletes */
		global MockDml.RecordHistory UNDELETED {
			get {
				return this.histories?.undeleted;
			}
		}
		/** @description Updates */
		global MockDml.RecordHistory UPDATED {
			get {
				return this.histories?.updated;
			}
		}
		/** @description Upserts */
		global MockDml.RecordHistory UPSERTED {
			get {
				return this.histories?.upserted;
			}
		}
		/**
		 * @description True by default, so a rollback restores the histories like a real database
		 * Set it to false to skip the copy each savepoint takes
		 */
		global Boolean resetOnRollback { get; set; }
		/** @description Each operation's history; eraseAllHistories and rollbacks replace it */
		private MockDml.Database histories { get; set; }

		/** @description Private, since callers read the current one from MockDatabase.Dml */
		@TestVisible
		private State() {
			this.FAILURES = new List<MockDml.ConditionalFailure>{};
			this.SAVEPOINTS = new MockDml.SavepointHistory();
			this.histories = new MockDml.Database();
			this.resetOnRollback = true;
		}

		/** @description Resets every operation's history to empty */
		global void eraseAllHistories() {
			this.histories = new MockDml.Database();
		}

		/** @description Replaces any other failures, so every DML operation fails */
		global void shouldFail() {
			this.shouldSucceed();
			MockDml.ConditionalFailure failure = new MockDml.BaseFailure();
			this.shouldFailIf(failure);
		}

		/**
		 * @description Adds a conditional failure rule to the mock DML operations
		 * @param failure The conditional failure implementation that determines when operations should fail
		 */
		global void shouldFailIf(MockDml.ConditionalFailure failure) {
			this.FAILURES?.add(failure);
		}

		/** @description Clears all failure conditions, allowing all DML operations to succeed */
		global void shouldSucceed() {
			this.FAILURES?.clear();
		}

		/**
		 * @description Copies the histories for a savepoint, so a rollback can restore them
		 * @return The copy, or null if resetOnRollback is off
		 */
		@TestVisible
		private MockDml.Database capture() {
			return this.resetOnRollback == true ? this.histories?.snapshot() : null;
		}

		/**
		 * @description Replaces the histories with a copy of a savepoint's, so a later rollback restores the same state
		 * @param copy The savepoint's copy, or null to keep the histories
		 */
		@TestVisible
		private void restore(MockDml.Database copy) {
			this.histories = copy?.snapshot() ?? this.histories;
		}
	}

	// **** PRIVATE **** //
	/** @description Records a savepoint operation's DML statement, which simulated usage doesn't see, though it's real */
	private void recordDmlStatement() {
		Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = new Map<DatabaseLayerLimits.GovernorLimit, Integer>{
			DatabaseLayer.Limits.DML_STATEMENTS => 1
		};
		DatabaseLayerLimits.record(costs);
	}

	/** @description Fails every record, for MockDatabase.Dml.shouldFail() */
	private class BaseFailure implements MockDml.ConditionalFailure {
		/**
		 * @description Always returns a DML exception to simulate failure
		 * @param operation The DML operation (unused)
		 * @param record The record being processed (unused)
		 * @return A DmlException to be thrown
		 */
		public Exception checkFailure(Dml.Operation operation, SObject record) {
			return new System.DmlException();
		}
	}

	/** @description Serializes like Database.LeadConvertResult, which has an Id for each record instead of one Id */
	private virtual class LeadConvertResult extends MockDml.Result {
		/** @description Lowercase, to match Database.LeadConvertResult's JSON */
		private Id accountid;
		/** @description Lowercase, to match Database.LeadConvertResult's JSON */
		private Id contactid;
		/** @description Lowercase, to match Database.LeadConvertResult's JSON */
		private Id leadid;
		/** @description Lowercase, to match Database.LeadConvertResult's JSON */
		private Id opportunityid;

		/**
		 * @description Builds a result for the lead, with its Id
		 * @param lead The lead being converted
		 */
		private LeadConvertResult(Lead lead) {
			super(lead);
		}

		/**
		 * @description Sets the Id that matches the record's type
		 * @param record A lead, account, contact or opportunity; other types and null are ignored
		 * @return This LeadConvertResult instance for method chaining
		 */
		protected override Result setId(SObject record) {
			SObjectType objectType = record?.getSObjectType();
			if (objectType == Account.SObjectType) {
				this.accountid = record?.Id;
			} else if (objectType == Contact.SObjectType) {
				this.contactid = record?.Id;
			} else if (objectType == Lead.SObjectType) {
				this.leadid = record?.Id;
			} else if (objectType == Opportunity.SObjectType) {
				this.opportunityid = record?.Id;
			}
			return this;
		}

		/**
		 * @description Sets the Id of each record the conversion links to
		 * @param records The account, contact and opportunity; null entries are skipped
		 * @return This LeadConvertResult instance for method chaining
		 */
		private LeadConvertResult setIds(List<SObject> records) {
			for (SObject record : records) {
				this.setId(record);
			}
			return this;
		}
	}

	/** @description Serializes like each Database result type but LeadConvertResult, ex: SaveResult, DeleteResult */
	private virtual class RecordResult extends MockDml.Result {
		/** @description The record's Id, or null for a failed insert */
		private Id id;

		/**
		 * @description Builds a result for the record, with the record's Id
		 * @param record The record the result is for
		 */
		protected RecordResult(SObject record) {
			super(record);
		}

		/**
		 * @description Uses the record's Id, or generates one for a successful platform event, which has none
		 * @param record The record the result is for
		 * @return This RecordResult instance for method chaining
		 */
		protected override Result setId(SObject record) {
			if (record?.Id != null) {
				this.id = record?.Id;
			} else if (this.success == true) {
				this.id = MockRecord.initRecordId(record?.getSObjectType());
			}
			return this;
		}

		/**
		 * @description Removes the Id, since a failed insert's result has none
		 * @return This RecordResult instance for method chaining
		 */
		private Result clearId() {
			this.id = null;
			return this;
		}
	}

	/** @description Mocks Database.UpsertResult, which adds whether the upsert created the record */
	private class UpsertResult extends MockDml.RecordResult {
		/** @description Matches Database.UpsertResult's JSON */
		private Boolean created;

		/**
		 * @description Builds an upsert result for the record
		 * @param record The record the result is for
		 * @param created Whether the upsert created the record, rather than updating it
		 */
		private UpsertResult(SObject record, Boolean created) {
			super(record);
			this.created = created;
		}
	}

	/**
	 * @description Database result types can't be constructed, but JSON can deserialize this into one
	 * Every result type has `errors` and `success`
	 */
	private abstract class Result {
		/** @description Serializes into the result's Database.Error list */
		protected List<MockError> errors;
		/** @description Whether the operation succeeded (no errors) */
		protected Boolean success {
			get {
				return this.errors?.isEmpty() != false;
			}
		}

		/**
		 * @description Builds a successful result for the record
		 * @param record The record the result is for
		 */
		protected Result(SObject record) {
			// Assigned before setId, which reads success
			this.errors = new List<MockError>{};
			this.setId(record);
		}

		/**
		 * @description Sets the result's Id fields from the record, in the shape its Database result type uses
		 * @param record The record the result is for
		 * @return This Result instance for method chaining
		 */
		protected abstract Result setId(SObject record);

		/**
		 * @description Adds an error, which makes the result a failure
		 * @param error The error to add
		 * @return This Result instance for method chaining
		 */
		protected Result addError(MockError error) {
			this.errors?.add(error);
			return this;
		}
	}
}
