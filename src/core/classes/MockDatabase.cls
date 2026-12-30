/**
 * @description Stores every mock module's state, so one call resets it all
 * Each module's state reads like a namespace, ex: MockDatabase.Dml.INSERTED
 */
@IsTest
global class MockDatabase {
	// **** MEMBERS **** //
	/** @description Each simulated DML operation's history, the DML failures, and the savepoints */
	global static MockDml.State Dml { get; private set; }
	/** @description Each simulated email that sent, and the email failures */
	global static MockEmails.State Emails { get; private set; }
	/** @description The simulator for every query without one of its own */
	global static MockSoql.State Soql { get; private set; }
	/** @description The simulator that each duplicate check asks */
	global static MockDuplicates.State Duplicates { get; private set; }
	/** @description Each custom permission's grants and revokes */
	global static MockPermissions.State Permissions { get; private set; }
	/** @description Each Custom Metadata Type's mock records */
	global static MockCmdt.State Cmdt { get; private set; }
	/** @description Simulated governor limit usage, which DatabaseLayer's limit checks read once simulation is on */
	global static MockDatabase.LimitState Limits { get; private set; }

	static {
		MockDatabase.initialize();
	}

	// **** PUBLIC **** //
	/** @description Returns every module's mock state and configuration to how it is at the start of a test */
	global static void reset() {
		MockDatabase.Cmdt?.resetAll();
		MockDatabase.Limits?.stopSimulating();
		MockDatabase.initialize();
	}

	// **** PRIVATE **** //
	/** @description Gives each module a new state */
	private static void initialize() {
		MockDatabase.Dml = new MockDml.State();
		MockDatabase.Emails = new MockEmails.State();
		MockDatabase.Soql = new MockSoql.State();
		MockDatabase.Duplicates = new MockDuplicates.State();
		MockDatabase.Permissions = new MockPermissions.State();
		MockDatabase.Cmdt = new MockCmdt.State();
		MockDatabase.Limits = new MockDatabase.LimitState();
	}

	/**
	 * @description Inside MockDml, the deprecated MockDml.MockDatabase property hides this class's statics
	 * So MockDml reaches its state through an instance, until v5.0.0 removes that property
	 * @return MockDatabase.Dml
	 */
	@TestVisible
	private MockDml.State getDmlState() {
		return MockDatabase.Dml;
	}

	// **** INNER TYPES **** //
	/**
	 * @description Simulated governor limit usage, off until simulate() or a limit's setUsage()
	 * Ex: MockDatabase.Limits.QUERIES.setUsage(100)
	 * Off by default, so subscriber tests that loop over mocks pass
	 * Rollbacks don't restore it, like the platform's usage
	 */
	global class LimitState {
		/** @description Simulated aggregate queries, which each subquery spends */
		global MockDatabase.SimulatedLimit AGGREGATE_QUERIES { get; private set; }
		/** @description Simulated DML rows, which each DML statement spends per record */
		global MockDatabase.SimulatedLimit DML_ROWS { get; private set; }
		/** @description Simulated DML statements, which each DML operation, savepoint, and savepoint release spends */
		global MockDatabase.SimulatedLimit DML_STATEMENTS { get; private set; }
		/** @description Simulated email invocations, which each send spends */
		global MockDatabase.SimulatedLimit EMAIL_INVOCATIONS { get; private set; }
		/** @description Simulated fetch calls on Apex cursors, which each cursor fetch spends */
		global MockDatabase.SimulatedLimit FETCH_CALLS_ON_APEX_CURSOR { get; private set; }
		/** @description Simulated SOQL queries, which each query, cursor fetch, and email template render spends */
		global MockDatabase.SimulatedLimit QUERIES { get; private set; }
		/** @description Simulated query rows, which each cursor fetch spends per row */
		global MockDatabase.SimulatedLimit QUERY_ROWS { get; private set; }
		/** @description Each simulated limit, by the DatabaseLayerLimits limit it simulates */
		private final Map<DatabaseLayerLimits.GovernorLimit, MockDatabase.SimulatedLimit> simulatedLimits;

		/** @description Private, since callers read the current one from MockDatabase.Limits */
		private LimitState() {
			this.simulatedLimits = new Map<DatabaseLayerLimits.GovernorLimit, MockDatabase.SimulatedLimit>{};
			this.AGGREGATE_QUERIES = this.track(DatabaseLayerLimits.AGGREGATE_QUERIES);
			this.DML_ROWS = this.track(DatabaseLayerLimits.DML_ROWS);
			this.DML_STATEMENTS = this.track(DatabaseLayerLimits.DML_STATEMENTS);
			this.EMAIL_INVOCATIONS = this.track(DatabaseLayerLimits.EMAIL_INVOCATIONS);
			this.FETCH_CALLS_ON_APEX_CURSOR = this.track(DatabaseLayerLimits.FETCH_CALLS_ON_APEX_CURSOR);
			this.QUERIES = this.track(DatabaseLayerLimits.QUERIES);
			this.QUERY_ROWS = this.track(DatabaseLayerLimits.QUERY_ROWS);
		}

		/** @description Makes DatabaseLayer's limit checks use the simulated usage, in place of the platform's */
		global void simulate() {
			DatabaseLayerLimits.meter = new MockDatabase.SimulatedMeter();
		}

		/** @description Makes DatabaseLayer's limit checks read the platform's usage again */
		private void stopSimulating() {
			DatabaseLayerLimits.meter = new DatabaseLayerLimits.Meter();
		}

		/**
		 * @description Simulates a limit, so SimulatedMeter reads and adds to its usage
		 * @param governorLimit The limit DatabaseLayer checks
		 * @return The limit's simulated usage
		 */
		private MockDatabase.SimulatedLimit track(DatabaseLayerLimits.GovernorLimit governorLimit) {
			MockDatabase.SimulatedLimit simulatedLimit = new MockDatabase.SimulatedLimit();
			this.simulatedLimits?.put(governorLimit, simulatedLimit);
			return simulatedLimit;
		}
	}

	/**
	 * @description One governor limit's simulated usage, ex: MockDatabase.Limits.QUERIES
	 * DatabaseLayer's limit checks read and add to it once simulation is on
	 */
	global class SimulatedLimit {
		/** @description How much of the limit the simulated operations have spent */
		private Integer usage;

		/** @description Private, since callers read each one from MockDatabase.Limits */
		private SimulatedLimit() {
			this.usage = 0;
		}

		/**
		 * @description The limit's simulated usage
		 * @return The usage, or 0 if nothing spent it
		 */
		global Integer getUsage() {
			return this.usage;
		}

		/**
		 * @description Turns on simulation, and sets the limit's usage
		 * Ex: set it to the limit, so the next operation that spends it fails
		 * @param usage The usage, or null for 0
		 */
		global void setUsage(Integer usage) {
			MockDatabase.Limits?.simulate();
			this.usage = usage ?? 0;
		}

		/**
		 * @description Adds an operation's spend to the limit's simulated usage
		 * @param amount How much of the limit the operation spends
		 */
		private void spend(Integer amount) {
			this.usage += amount;
		}
	}

	/** @description What a rollback to a savepoint restores: the DML histories and sent emails, per resetOnRollback */
	public class Snapshot {
		/** @description The DML histories when the savepoint was set, or null if Dml.resetOnRollback was off */
		private MockDml.Database dmlHistories;
		/** @description The sent emails when the savepoint was set, or null if Emails.resetOnRollback was off */
		private MockEmails.EmailHistory sentEmails;

		/** @description Copies the state that each module's resetOnRollback restores */
		@TestVisible
		private Snapshot() {
			this.dmlHistories = MockDatabase.Dml?.capture();
			this.sentEmails = MockDatabase.Emails?.capture();
		}

		/** @description Restores each module's copy */
		public void restore() {
			MockDatabase.Dml?.restore(this.dmlHistories);
			MockDatabase.Emails?.restore(this.sentEmails);
		}
	}

	/** @description Reads MockDatabase.Limits, and adds each operation's spend to it */
	private class SimulatedMeter extends DatabaseLayerLimits.Meter {
		/**
		 * @description Adds an operation's spend to the limit's simulated usage
		 * @param governorLimit The limit the operation spends
		 * @param amount How much of the limit the operation spends
		 */
		public override void spend(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount) {
			MockDatabase.Limits?.simulatedLimits?.get(governorLimit)?.spend(amount);
		}

		/**
		 * @description How much of a governor limit the simulated operations have spent
		 * @param governorLimit The limit
		 * @return The simulated usage, or 0 if the limit isn't simulated
		 */
		public override Integer getUsage(DatabaseLayerLimits.GovernorLimit governorLimit) {
			return MockDatabase.Limits?.simulatedLimits?.get(governorLimit)?.getUsage() ?? 0;
		}
	}
}
