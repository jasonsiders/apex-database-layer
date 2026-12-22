/**
 * @description Loads the DML and SOQL plugins that DatabaseLayerParameter__mdt records register
 */
public class DatabaseLayerPlugins {
	// **** CONSTANTS **** //
	/**
	 * @description The DatabaseLayerParameter__mdt API name that the framework uses to identify a configured DML Plugin
	 */
	private static final String DML_PLUGIN_PARAM = 'DmlPreAndPostProcessor';
	/**
	 * @description The DatabaseLayerParameter__mdt API name that the framework uses to identify a configured SOQL Plugin
	 */
	private static final String SOQL_PLUGIN_PARAM = 'SoqlPreAndPostProcessor';

	// **** PUBLIC **** //
	/**
	 * @description The DML pre and post processor registered by the DmlPreAndPostProcessor parameter, or null
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public Dml.PreAndPostProcessor Dml { get; private set; }
	/**
	 * @description The SOQL pre and post processor registered by the SoqlPreAndPostProcessor parameter, or null
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public Soql.PreAndPostProcessor Soql { get; private set; }

	/**
	 * @description Initialize the Dml/Soql plugins based on current DatabaseLayerParameter__mdt values
	 */
	public void init() {
		DatabaseLayer.Utils?.resetParameters();
		String dmlClassName = DatabaseLayer.Utils?.getParameter(DML_PLUGIN_PARAM);
		String soqlClassName = DatabaseLayer.Utils?.getParameter(SOQL_PLUGIN_PARAM);
		Object dmlPlugin = this.initPlugin(DML_PLUGIN_PARAM);
		// One instance serves both parameters when they name the same class, so it loads, and warns, once
		Object soqlPlugin = (soqlClassName == dmlClassName) ? dmlPlugin : this.initPlugin(SOQL_PLUGIN_PARAM);
		// Skips a plugin of the wrong type, since a TypeException here would break every DatabaseLayer call
		this.Dml = (dmlPlugin instanceof Dml.PreAndPostProcessor) ? (Dml.PreAndPostProcessor) dmlPlugin : null;
		this.Soql = (soqlPlugin instanceof Soql.PreAndPostProcessor) ? (Soql.PreAndPostProcessor) soqlPlugin : null;
	}

	/**
	 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record.
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @return The instantiated plugin object, or null if initialization fails
	 */
	// A plugin that fails to load is skipped with a warning, so a bad parameter can't break every operation
	@SuppressWarnings('PMD.AvoidDebugStatements')
	public Object initPlugin(String parameterName) {
		String className;
		try {
			className = DatabaseLayer.Utils?.getParameter(parameterName);
			return (className != null) ? Type.forName(className)?.newInstance() : null;
		} catch (Exception error) {
			String source = DatabaseLayerPlugins.class.getName();
			String message = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
			System.debug(System.LoggingLevel.WARN, message);
			return null;
		}
	}
}
