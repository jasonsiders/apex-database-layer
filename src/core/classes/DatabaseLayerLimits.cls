/**
 * @description The governor limits that DatabaseLayer checks before an operation spends them, ex: DatabaseLayerLimits.QUERIES
 * Each check throws a catchable DatabaseLayer.LimitException, before the platform would throw a System.LimitException
 */
public class DatabaseLayerLimits {
	// **** CONSTANTS **** //
	/** @description Aggregate queries, which each subquery spends */
	public static final DatabaseLayerLimits.GovernorLimit AGGREGATE_QUERIES;
	/** @description DML rows, which each DML statement spends per record */
	public static final DatabaseLayerLimits.GovernorLimit DML_ROWS;
	/** @description DML statements, which each DML operation, savepoint, savepoint release, and rollback spends */
	public static final DatabaseLayerLimits.GovernorLimit DML_STATEMENTS;
	/** @description Email invocations, which each send spends */
	public static final DatabaseLayerLimits.GovernorLimit EMAIL_INVOCATIONS;
	/** @description Fetch calls on Apex cursors, which each cursor fetch spends */
	public static final DatabaseLayerLimits.GovernorLimit FETCH_CALLS_ON_APEX_CURSOR;
	/** @description SOQL queries, which each query, cursor fetch, and email template render spends */
	public static final DatabaseLayerLimits.GovernorLimit QUERIES;
	/** @description Query rows, which each cursor fetch spends per row */
	public static final DatabaseLayerLimits.GovernorLimit QUERY_ROWS;

	// **** MEMBERS **** //
	/**
	 * @description Reads and records simulated usage, in place of the platform's
	 * Null, so the limit checks read the platform's usage, until MockDatabase.Limits turns on simulation
	 */
	@TestVisible
	private static DatabaseLayerLimits.Meter meter;

	static {
		AGGREGATE_QUERIES = new DatabaseLayerLimits.GovernorLimit(
			'aggregate queries',
			DatabaseLayerLimits.Kind.AGGREGATE_QUERIES
		);
		DML_ROWS = new DatabaseLayerLimits.GovernorLimit('DML rows', DatabaseLayerLimits.Kind.DML_ROWS);
		DML_STATEMENTS = new DatabaseLayerLimits.GovernorLimit(
			'DML statements',
			DatabaseLayerLimits.Kind.DML_STATEMENTS
		);
		EMAIL_INVOCATIONS = new DatabaseLayerLimits.GovernorLimit(
			'Email Invocations',
			DatabaseLayerLimits.Kind.EMAIL_INVOCATIONS
		);
		FETCH_CALLS_ON_APEX_CURSOR = new DatabaseLayerLimits.GovernorLimit(
			'fetch calls on Apex cursors',
			DatabaseLayerLimits.Kind.FETCH_CALLS_ON_APEX_CURSOR
		);
		QUERIES = new DatabaseLayerLimits.GovernorLimit('SOQL queries', DatabaseLayerLimits.Kind.QUERIES);
		QUERY_ROWS = new DatabaseLayerLimits.GovernorLimit('query rows', DatabaseLayerLimits.Kind.QUERY_ROWS);
	}

	// **** INNER TYPES **** //
	/**
	 * @description One governor limit, which callers check before an operation spends it, then spend once it passes
	 * Ex: DatabaseLayerLimits.QUERIES.check(1)
	 */
	public class GovernorLimit {
		/** @description The limit's name, as the platform's System.LimitException message words it */
		private final String name;
		/** @description Which System.Limits methods read this limit */
		private final DatabaseLayerLimits.Kind kind;

		/**
		 * @description Private, so the only limits are DatabaseLayerLimits' constants
		 * @param name The limit's name, ex: SOQL queries
		 * @param kind Which System.Limits methods read this limit
		 */
		private GovernorLimit(String name, DatabaseLayerLimits.Kind kind) {
			this.name = name;
			this.kind = kind;
		}

		/**
		 * @description Checks that an operation's spend of this limit fits the budget
		 * Callers check each limit an operation spends, then spend each once the operation passes every check
		 * @param amount How much of the limit the operation spends
		 * @throws DatabaseLayer.LimitException When the operation would exceed the limit
		 */
		public void check(Integer amount) {
			Integer usage = this.getUsage() + amount;
			Integer maximum = this.getMaximum();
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
		 * @description How much of this limit the transaction has spent
		 * @return The simulated usage once simulation is on, else the platform's, ex: System.Limits.getQueries()
		 */
		private Integer getUsage() {
			return DatabaseLayerLimits.meter?.getUsage(this) ?? this.getPlatformUsage();
		}

		/**
		 * @description The most of this limit the transaction can spend
		 * @return The platform's limit, ex: System.Limits.getLimitQueries()
		 */
		private Integer getMaximum() {
			switch on this.kind {
				when AGGREGATE_QUERIES {
					return System.Limits.getLimitAggregateQueries();
				}
				when DML_ROWS {
					return System.Limits.getLimitDmlRows();
				}
				when DML_STATEMENTS {
					return System.Limits.getLimitDmlStatements();
				}
				when EMAIL_INVOCATIONS {
					return System.Limits.getLimitEmailInvocations();
				}
				when FETCH_CALLS_ON_APEX_CURSOR {
					return System.Limits.getLimitFetchCallsOnApexCursor();
				}
				when QUERIES {
					return System.Limits.getLimitQueries();
				}
				when else {
					return System.Limits.getLimitQueryRows();
				}
			}
		}

		/**
		 * @description How much of this limit the platform has recorded
		 * @return The platform's usage, ex: System.Limits.getQueries()
		 */
		private Integer getPlatformUsage() {
			switch on this.kind {
				when AGGREGATE_QUERIES {
					return System.Limits.getAggregateQueries();
				}
				when DML_ROWS {
					return System.Limits.getDmlRows();
				}
				when DML_STATEMENTS {
					return System.Limits.getDmlStatements();
				}
				when EMAIL_INVOCATIONS {
					return System.Limits.getEmailInvocations();
				}
				when FETCH_CALLS_ON_APEX_CURSOR {
					return System.Limits.getFetchCallsOnApexCursor();
				}
				when QUERIES {
					return System.Limits.getQueries();
				}
				when else {
					return System.Limits.getQueryRows();
				}
			}
		}

		/**
		 * @description Throws with the platform's wording, ex: "Too many SOQL queries: 101"
		 * @param usage The usage the operation would reach
		 * @throws DatabaseLayer.LimitException Always
		 */
		private void throwLimitException(Integer usage) {
			String message = 'Too many ' + this.name + ': ' + usage;
			DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
			throw error;
		}
	}

	/** @description Reads and records simulated usage; MockDatabase.Limits implements it */
	public interface Meter {
		/**
		 * @description How much of a limit the transaction has spent
		 * @param governorLimit The limit
		 * @return The simulated usage
		 */
		Integer getUsage(DatabaseLayerLimits.GovernorLimit governorLimit);

		/**
		 * @description Records an operation's spend of a limit, once it passes every check
		 * @param governorLimit The limit the operation spends
		 * @param amount How much of the limit the operation spends
		 */
		void spend(DatabaseLayerLimits.GovernorLimit governorLimit, Integer amount);
	}

	/** @description Which System.Limits methods read each limit; QUERY_ROWS is last, since each switch's else reads it */
	private enum Kind {
		AGGREGATE_QUERIES,
		DML_ROWS,
		DML_STATEMENTS,
		EMAIL_INVOCATIONS,
		FETCH_CALLS_ON_APEX_CURSOR,
		QUERIES,
		QUERY_ROWS
	}
}
