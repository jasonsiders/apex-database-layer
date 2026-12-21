/**
 * @description Loads the DML and SOQL plugins that DatabaseLayerParameter__mdt records register
 */
public class DatabaseLayerPlugins {
	/**
	 * @description The DatabaseLayerParameter__mdt API name that the framework uses to identify a configured DML Plugin
	 */
	private static final String DML_PLUGIN_PARAM = 'DmlPreAndPostProcessor';
	/**
	 * @description The DatabaseLayerParameter__mdt API name that the framework uses to identify a configured SOQL Plugin
	 */
	private static final String SOQL_PLUGIN_PARAM = 'SoqlPreAndPostProcessor';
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
		Object dmlPlugin = this.initPlugin(DML_PLUGIN_PARAM);
		Object soqlPlugin = this.isSharedPlugin(dmlPlugin) ? dmlPlugin : this.initPlugin(SOQL_PLUGIN_PARAM);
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
			String msg = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
			System.debug(System.LoggingLevel.WARN, msg);
			return null;
		}
	}

	/**
	 * @description Checks whether the SOQL parameter names the class the DML plugin loaded from. One instance then
	 * serves both, so it loads once, and a DatabaseLayerLogger.Nebula without Nebula warns once.
	 * @param dmlPlugin The loaded DML plugin, or null
	 * @return True when the DML plugin loaded and both parameters name its class
	 */
	private Boolean isSharedPlugin(Object dmlPlugin) {
		String dmlClassName = DatabaseLayer.Utils?.getParameter(DML_PLUGIN_PARAM);
		String soqlClassName = DatabaseLayer.Utils?.getParameter(SOQL_PLUGIN_PARAM);
		return dmlPlugin != null && dmlClassName == soqlClassName;
	}
}
