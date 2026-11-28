const { jestConfig } = require("@salesforce/sfdx-lwc-jest/config");

module.exports = {
	...jestConfig,
	// Jest's LWC resolver finds a module by its .js file, which a CSS-only module doesn't have
	moduleNameMapper: {
		...jestConfig.moduleNameMapper,
		"^c/flowEditorStyles$": "<rootDir>/src/core/lwc/flowEditorStyles/flowEditorStyles.css"
	},
	modulePathIgnorePatterns: ["<rootDir>/.localdevserver"]
};
