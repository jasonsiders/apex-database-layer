/**
 * @description Stores every mock module's state, so one call resets it all
 * Each module's state reads like a namespace, ex: MockDatabase.Dml.INSERTED
 */
@IsTest
global class MockDatabase {
	// **** MEMBERS **** //
	/** @description Each simulated DML operation's history, the DML failures, and the savepoints */
	global static MockDml.State Dml { get; private set; }

	static {
		MockDatabase.initialize();
	}

	// **** PUBLIC **** //
	/** @description Returns every module's mock state and configuration to how it is at the start of a test */
	global static void reset() {
		MockDatabase.initialize();
	}

	// **** PRIVATE **** //
	/** @description Gives each module a new state */
	private static void initialize() {
		MockDatabase.Dml = new MockDml.State();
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
	/** @description What a rollback to a savepoint restores: the DML histories, unless Dml.resetOnRollback is off */
	public class Snapshot {
		/** @description A copy of the DML histories when the savepoint was set, or null if resetOnRollback was off */
		private MockDml.Database dmlHistories;

		/** @description Copies the state each module restores on rollback */
		@TestVisible
		private Snapshot() {
			Boolean resetsDml = MockDatabase.Dml?.resetOnRollback == true;
			this.dmlHistories = resetsDml ? MockDatabase.Dml?.histories?.snapshot() : null;
		}

		/** @description Restores a copy, so DML after this rollback doesn't change what a later rollback restores */
		public void restore() {
			MockDatabase.Dml.histories = this.dmlHistories?.snapshot() ?? MockDatabase.Dml?.histories;
		}
	}
}
