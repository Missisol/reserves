export type ThemeValue = 'light' | 'dark' | 'light dark'

export interface Theme {
  name: string;
  value: ThemeValue;
  className: string;
}

