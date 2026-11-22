import js from "@eslint/js"
import globals from "globals"
import tseslint from "typescript-eslint"
import pluginVue from "eslint-plugin-vue"
import css from "@eslint/css"
import { defineConfig } from "eslint/config"

export default defineConfig([
  { 
    files: ["**/*.{js,mjs,cjs,ts,mts,cts,vue}"],
    plugins: { js }, 
    extends: ["js/recommended"], 
    languageOptions: { 
      globals: {...globals.browser},
    },
  },
  ...tseslint.configs.recommended,
  ...pluginVue.configs["flat/recommended"].map(config => ({
    ...config,
    files: ["**/*.vue"],
  })),
  { 
    files: ["**/*.vue"], 
    rules: {
      'vue/attribute-hyphenation': ['error', 'never'],
      'vue/v-on-event-hyphenation': ['error', 'never'],
    },
    languageOptions: { 
      parserOptions: { parser: tseslint.parser } 
    }
  },
  { 
    files: ["**/*.css"], 
    plugins: { css }, 
    language: "css/css", 
    extends: ["css/recommended"],
    rules: {
      'css/no-invalid-properties': 'off',
    },
  },
])
