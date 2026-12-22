/** @description Lets flows undelete records via `DatabaseLayer.Dml`, with access level and all-or-none options */
public inherited sharing class InvocableDmlUndeleteRecords extends InvocableDml {
	// **** PUBLIC **** //
	/**
	 * @description Undeletes every input's records in one DML operation, so a bulk run can't exhaust the DML limit
	 * One operation takes one set of settings, so the first input's apply to all
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	@InvocableMethod(
		category='Database Layer'
		configurationEditor='c-dml-records-editor'
		description='Restore one or more records from the Recycle Bin, with control over the access level and partial success.'
		iconName='resource:InvocableDmlUndeleteRecordsIcon:icon'
		label='DML: Undelete Record(s)'
	)
	public static List<InvocableDml.Output> invoke(List<InvocableDml.Input> inputs) {
		return new InvocableDmlUndeleteRecords()?.run(inputs);
	}

	/**
	 * @description Goes through DatabaseLayer.Dml, so plugins and MockDml apply to flows too
	 * @param records The records to undelete
	 * @param settings The input whose settings apply to the operation
	 * @return The results, in record order
	 */
	protected override List<InvocableDmlResult> doDml(List<SObject> records, InvocableDml.Input settings) {
		Boolean allOrNone = settings?.getAllOrNone();
		System.AccessLevel accessLevel = settings?.getAccessLevel();
		List<Database.UndeleteResult> results = DatabaseLayer.Dml?.doUndelete(records, allOrNone, accessLevel);
		return InvocableDmlResult.fromList(results);
	}

	// **** PRIVATE **** //
	/** @description Only the invocable method creates instances, so callers go through it, like Flow does */
	@SuppressWarnings('PMD.EmptyStatementBlock')
	private InvocableDmlUndeleteRecords() {
		// Nothing to initialize
	}
}
