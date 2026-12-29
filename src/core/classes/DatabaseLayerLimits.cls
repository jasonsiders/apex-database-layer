/**
 * @description The governor limits that DatabaseLayer checks before an operation spends them, ex: DatabaseLayerLimits.QUERIES
 * Each check throws a catchable DatabaseLayer.LimitException, before the platform would throw a System.LimitException
 */
global class DatabaseLayerLimits {
	// **** MEMBERS **** //
	/** @description Aggregate queries, which each subquery spends */
	global static final DatabaseLayerLimits.GovernorLimit AGGREGATE_QUERIES;
	/** @description DML rows, which each DML statement spends per record */
	global static final DatabaseLayerLimits.GovernorLimit DML_ROWS;
	/** @description DML statements, which each DML operation, savepoint, and savepoint release spends */
	global static final DatabaseLayerLimits.GovernorLimit DML_STATEMENTS;
	/** @description Email invocations, which each send spends */
	global static final DatabaseLayerLimits.GovernorLimit EMAIL_INVOCATIONS;
	/** @description Fetch calls on Apex cursors, which each cursor fetch spends */
	global static final DatabaseLayerLimits.GovernorLimit FETCH_CALLS_ON_APEX_CURSOR;
	/** @description SOQL queries, which each query, cursor fetch, and email template render spends */
	global static final DatabaseLayerLimits.GovernorLimit QUERIES;
	/** @description Query rows, which each cursor fetch spends per row */
	global static final DatabaseLayerLimits.GovernorLimit QUERY_ROWS;
	/**
	 * @description Reads each limit's usage, and records each spend
	 * MockDatabase.Limits replaces it to simulate usage
	 */
	@TestVisible
	private static DatabaseLayerLimits.Meter meter;

	static {
		AGGREGATE_QUERIES = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.AggregateQueries());
		DML_ROWS = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.DmlRows());
		DML_STATEMENTS = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.DmlStatements());
		EMAIL_INVOCATIONS = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.EmailInvocations());
		FETCH_CALLS_ON_APEX_CURSOR = new DatabaseLayerLimits.GovernorLimit(
			new DatabaseLayerLimits.FetchCallsOnApexCursor()
		);
		QUERIES = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.Queries());
		QUERY_ROWS = new DatabaseLayerLimits.GovernorLimit(new DatabaseLayerLimits.QueryRows());
		meter = new DatabaseLayerLimits.Meter();
	}

	// **** INNER TYPES **** //
	/**
	 * @description One governor limit, which callers check before an operation spends it, then spend once it passes
	 * Ex: DatabaseLayerLimits.QUERIES.check(1)
	 */
	global class GovernorLimit {
		/** @description Reads the platform's maximum and usage of this limit */
		private final DatabaseLayerLimits.PlatformLimit platformLimit;

		/**
		 * @description Private, so the only limits are DatabaseLayerLimits' constants
		 * @param platformLimit Reads the platform's maximum and usage of this limit
		 */
		private GovernorLimit(DatabaseLayerLimits.PlatformLimit platformLimit) {
			this.platformLimit = platformLimit;
		}

		/**
		 * @description Checks that an operation's spend of this limit fits the budget
		 * Callers check each limit an operation spends, then spend each once the operation passes every check
		 * @param amount How much of the limit the operation spends
		 * @throws DatabaseLayer.LimitException When the operation would exceed the limit
		 */
		public void check(Integer amount) {
			Integer usage = DatabaseLayerLimits.meter?.getUsage(this) + amount;
			Integer maximum = this.platformLimit?.getMaximum();
			if (usage > maximum) {
				this.throwLimitException(usage);
			}
		}

		/**
		 * @description Records an operation's spend of this limit, once it passes every check
		 * Simulated limits record it; the platform records real usage itself
		 * @param amount How much of the limit the operation spends
		 */
		public void spend(Integer amount) {
			DatabaseLayerLimits.meter?.spend(this, amount);
		}

		/**
		 * @description Throws with the platform's wording, ex: "Too many SOQL queries: 101"
		 * @param usage The usage the operation would reach
		 * @throws DatabaseLayer.LimitException Always
		 */
		private void throwLimitException(Integer usage) {
			String message = 'Too many ' + this.platformLimit?.name + ': ' + usage;
			DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
			throw error;
		}
	}

	/**
	 * @description Reads the platform's usage of each limit
	 * MockDatabase.Limits extends it to read and record simulated usage instead
	 */
	public virtual class Meter {
		/**
		 * @description How much of a limit the transaction has spent
		 * @param governorLimit The limit
		 * @return The platform's usage, ex: System.Limits.getQueries()
		 */
		public virtual Integer getUsage(DatabaseLayerLimits.GovernorLimit governorLimit) {
			return governorLimit?.platformLimit?.getUsage();
		}

		/**
		 * @description Records an operation's spend of a limit, once it passes every check
		 * @param governorLimit The limit the operation spends
		 * @param amount How much of the limit the operation spends
		 */
		public virtual void spend(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount) {
			// The platform records real usage itself
		}
	}

	/**
	 * @description Reads the platform's maximum and usage of one governor limit
	 * Apex requires a global abstract class's abstract methods to be global, so GovernorLimit wraps this instead
	 */
	private abstract class PlatformLimit {
		/** @description The limit's name, as the platform's System.LimitException message words it */
		private final String name;

		/**
		 * @description Names the limit
		 * @param name The limit's name, ex: SOQL queries
		 */
		protected PlatformLimit(String name) {
			this.name = name;
		}

		/**
		 * @description The most of this limit the transaction can spend
		 * @return The platform's limit, ex: System.Limits.getLimitQueries()
		 */
		public abstract Integer getMaximum();

		/**
		 * @description How much of this limit the transaction has spent
		 * @return The platform's usage, ex: System.Limits.getQueries()
		 */
		public abstract Integer getUsage();
	}

	/** @description The aggregate queries limit */
	private class AggregateQueries extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private AggregateQueries() {
			super('aggregate queries');
		}

		/**
		 * @description The most aggregate queries the transaction can spend
		 * @return System.Limits.getLimitAggregateQueries()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitAggregateQueries();
		}

		/**
		 * @description The aggregate queries the transaction has spent
		 * @return System.Limits.getAggregateQueries()
		 */
		public override Integer getUsage() {
			return System.Limits.getAggregateQueries();
		}
	}

	/** @description The DML rows limit */
	private class DmlRows extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private DmlRows() {
			super('DML rows');
		}

		/**
		 * @description The most DML rows the transaction can spend
		 * @return System.Limits.getLimitDmlRows()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitDmlRows();
		}

		/**
		 * @description The DML rows the transaction has spent
		 * @return System.Limits.getDmlRows()
		 */
		public override Integer getUsage() {
			return System.Limits.getDmlRows();
		}
	}

	/** @description The DML statements limit */
	private class DmlStatements extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private DmlStatements() {
			super('DML statements');
		}

		/**
		 * @description The most DML statements the transaction can spend
		 * @return System.Limits.getLimitDmlStatements()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitDmlStatements();
		}

		/**
		 * @description The DML statements the transaction has spent
		 * @return System.Limits.getDmlStatements()
		 */
		public override Integer getUsage() {
			return System.Limits.getDmlStatements();
		}
	}

	/** @description The email invocations limit */
	private class EmailInvocations extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private EmailInvocations() {
			super('Email Invocations');
		}

		/**
		 * @description The most email invocations the transaction can spend
		 * @return System.Limits.getLimitEmailInvocations()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitEmailInvocations();
		}

		/**
		 * @description The email invocations the transaction has spent
		 * @return System.Limits.getEmailInvocations()
		 */
		public override Integer getUsage() {
			return System.Limits.getEmailInvocations();
		}
	}

	/** @description The fetch calls on Apex cursors limit */
	private class FetchCallsOnApexCursor extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private FetchCallsOnApexCursor() {
			super('fetch calls on Apex cursors');
		}

		/**
		 * @description The most cursor fetch calls the transaction can spend
		 * @return System.Limits.getLimitFetchCallsOnApexCursor()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitFetchCallsOnApexCursor();
		}

		/**
		 * @description The cursor fetch calls the transaction has spent
		 * @return System.Limits.getFetchCallsOnApexCursor()
		 */
		public override Integer getUsage() {
			return System.Limits.getFetchCallsOnApexCursor();
		}
	}

	/** @description The SOQL queries limit */
	private class Queries extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private Queries() {
			super('SOQL queries');
		}

		/**
		 * @description The most SOQL queries the transaction can spend
		 * @return System.Limits.getLimitQueries()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitQueries();
		}

		/**
		 * @description The SOQL queries the transaction has spent
		 * @return System.Limits.getQueries()
		 */
		public override Integer getUsage() {
			return System.Limits.getQueries();
		}
	}

	/** @description The query rows limit */
	private class QueryRows extends DatabaseLayerLimits.PlatformLimit {
		/** @description Names the limit as the platform does */
		private QueryRows() {
			super('query rows');
		}

		/**
		 * @description The most query rows the transaction can spend
		 * @return System.Limits.getLimitQueryRows()
		 */
		public override Integer getMaximum() {
			return System.Limits.getLimitQueryRows();
		}

		/**
		 * @description The query rows the transaction has spent
		 * @return System.Limits.getQueryRows()
		 */
		public override Integer getUsage() {
			return System.Limits.getQueryRows();
		}
	}
}
