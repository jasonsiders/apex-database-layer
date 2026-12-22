/** @description Lets flows update records via `DatabaseLayer.Dml`, with access level and all DML options */
public inherited sharing class InvocableDmlUpdateRecords extends InvocableDml {
	// **** PUBLIC **** //
	/**
	 * @description Updates every input's records in one DML operation, so a bulk run can't exhaust the DML limit
	 * One operation takes one set of settings, so the first input's apply to all
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	@InvocableMethod(
		category='Database Layer'
		configurationEditor='c-dml-records-editor'
		description='Update one or more records, with control over the access level, partial success, and DML options.'
		iconName='slds:standard:record_update'
		label='DML: Update Record(s)'
	)
	public static List<InvocableDml.Output> invoke(List<InvocableDml.Input> inputs) {
		return new InvocableDmlUpdateRecords()?.run(inputs);
	}

	/**
	 * @description Goes through DatabaseLayer.Dml, so plugins and MockDml apply to flows too
	 * @param records The records to update
	 * @param settings The input whose settings apply to the operation
	 * @return The results, in record order
	 */
	protected override List<InvocableDmlResult> doDml(List<SObject> records, InvocableDml.Input settings) {
		Database.DmlOptions options = settings?.initDmlOptions();
		System.AccessLevel accessLevel = settings?.getAccessLevel();
		List<Database.SaveResult> results = DatabaseLayer.Dml?.doUpdate(records, options, accessLevel);
		return InvocableDmlResult.fromList(results);
	}

	// **** PRIVATE **** //
	/** @description Only the invocable method creates instances, so callers go through it, like Flow does */
	@SuppressWarnings('PMD.EmptyStatementBlock')
	private InvocableDmlUpdateRecords() {
		// Nothing to initialize
	}
}
