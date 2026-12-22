/** @description Loads the DML and SOQL plugins that DatabaseLayerParameter__mdt records register */
public class DatabaseLayerPlugins {
	// **** CONSTANTS **** //
	/** @description The DatabaseLayerParameter__mdt that names the DML plugin's class */
	private static final String DML_PLUGIN_PARAMETER = 'DmlPreAndPostProcessor';
	/** @description The DatabaseLayerParameter__mdt that names the SOQL plugin's class */
	private static final String SOQL_PLUGIN_PARAMETER = 'SoqlPreAndPostProcessor';

	// **** PUBLIC **** //
	/** @description The DML pre and post processor registered by the DmlPreAndPostProcessor parameter, or null */
	@TestVisible
	public Dml.PreAndPostProcessor Dml { get; private set; }
	/** @description The SOQL pre and post processor registered by the SoqlPreAndPostProcessor parameter, or null */
	@TestVisible
	public Soql.PreAndPostProcessor Soql { get; private set; }

	/** @description Loads the plugins the parameters name; tests call it again after mocking a parameter */
	public void init() {
		DatabaseLayer.Utils?.resetParameters();
		String dmlClassName = DatabaseLayer.Utils?.getParameter(DML_PLUGIN_PARAMETER);
		String soqlClassName = DatabaseLayer.Utils?.getParameter(SOQL_PLUGIN_PARAMETER);
		Object dmlPlugin = this.initPlugin(DML_PLUGIN_PARAMETER);
		// One instance serves both parameters when they name the same class, so it loads, and warns, once
		Object soqlPlugin = (soqlClassName == dmlClassName) ? dmlPlugin : this.initPlugin(SOQL_PLUGIN_PARAMETER);
		// Skips a plugin of the wrong type, since a TypeException here would break every DatabaseLayer call
		this.Dml = (dmlPlugin instanceof Dml.PreAndPostProcessor) ? (Dml.PreAndPostProcessor) dmlPlugin : null;
		this.Soql = (soqlPlugin instanceof Soql.PreAndPostProcessor) ? (Soql.PreAndPostProcessor) soqlPlugin : null;
	}

	/**
	 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record
	 * A plugin that fails to load is skipped with a warning, so a bad parameter can't break every operation
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @return The instantiated plugin object, or null if initialization fails
	 */
	public Object initPlugin(String parameterName) {
		String className;
		try {
			className = DatabaseLayer.Utils?.getParameter(parameterName);
			return (className != null) ? Type.forName(className)?.newInstance() : null;
		} catch (Exception error) {
			this.logInvalidPlugin(parameterName, className, error);
			return null;
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Warns in the debug log that a parameter's plugin failed to load and was skipped
	 * @param parameterName The DeveloperName of the parameter that names the plugin
	 * @param className The class name the parameter holds
	 * @param error Why the plugin failed to load
	 */
	private void logInvalidPlugin(String parameterName, String className, Exception error) {
		String source = DatabaseLayerPlugins.class.getName();
		String message = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
		System.debug(System.LoggingLevel.WARN, message);
	}
}
