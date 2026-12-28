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

	static {
		MockDatabase.initialize();
	}

	// **** PUBLIC **** //
	/** @description Returns every module's mock state and configuration to how it is at the start of a test */
	global static void reset() {
		MockDatabase.Cmdt?.resetAll();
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
	/** @description What a rollback to a savepoint restores: the DML histories and sent emails, per resetOnRollback */
	public class Snapshot {
		/** @description A copy of the DML histories when the savepoint was set, or null if Dml.resetOnRollback was off */
		private MockDml.Database dmlHistories;
		/** @description A copy of the sent emails when the savepoint was set, or null if Emails.resetOnRollback was off */
		private MockEmails.EmailHistory sentEmails;

		/** @description Copies the state that each module's resetOnRollback restores */
		@TestVisible
		private Snapshot() {
			Boolean resetsDml = MockDatabase.Dml?.resetOnRollback == true;
			Boolean resetsEmails = MockDatabase.Emails?.resetOnRollback == true;
			this.dmlHistories = resetsDml ? MockDatabase.Dml?.histories?.snapshot() : null;
			this.sentEmails = resetsEmails ? MockDatabase.Emails?.SENT?.copy() : null;
		}

		/** @description Restores copies, so operations after this rollback don't change what a later rollback restores */
		public void restore() {
			MockDatabase.Dml.histories = this.dmlHistories?.snapshot() ?? MockDatabase.Dml?.histories;
			this.sentEmails?.copyTo(MockDatabase.Emails?.SENT);
		}
	}
}
