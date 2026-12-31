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
	 * @description Fakes governor limit usage, so tests can force a DatabaseLayer.LimitException or count what mocks spent
	 * Ex: MockDatabase.Limits.setUsage(DatabaseLayer.Limits.QUERIES, 100), then read DatabaseLayer.Limits.QUERIES.getUsage()
	 * Off by default, so subscriber tests that loop over mocks pass
	 * Rollbacks don't restore it, like the platform's usage
	 */
	global class LimitState {
		/** @description Makes checks read simulated usage, starting at 0, which mocked operations add to */
		global void simulate() {
			DatabaseLayerLimits.simulatedUsage = DatabaseLayerLimits.simulatedUsage ??
				new Map<DatabaseLayerLimits.GovernorLimit, Integer>{};
		}

		/**
		 * @description Turns on simulation, and sets a limit's usage
		 * Ex: set it to the limit, so the next operation that spends it fails
		 * @param governorLimit The limit, ex: DatabaseLayer.Limits.QUERIES
		 * @param usage The usage, or null for 0
		 */
		global void setUsage(DatabaseLayerLimits.GovernorLimit governorLimit, Integer usage) {
			this.simulate();
			DatabaseLayerLimits.simulatedUsage?.put(governorLimit, usage ?? 0);
		}

		/** @description Makes checks read the platform's usage again */
		private void stopSimulating() {
			DatabaseLayerLimits.simulatedUsage = null;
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
}
