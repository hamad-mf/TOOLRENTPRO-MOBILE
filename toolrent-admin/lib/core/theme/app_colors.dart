import 'package:flutter/material.dart';

/// AppColors defines the complete color palette for the ToolRent Pro Admin app
/// following the blue + black/white theme specification.
class AppColors {
  AppColors._();
  
  // ============================================================================
  // LIGHT THEME COLORS
  // ============================================================================
  
  /// Primary blue for actions and highlights
  static const Color lightPrimary = Color(0xFF0D6EFD);
  
  /// Secondary gray for less prominent elements
  static const Color lightSecondary = Color(0xFF6C757D);
  
  /// Light gray background
  static const Color lightBackground = Color(0xFFF6F7F9);
  
  /// White surface for cards and panels
  static const Color lightSurface = Color(0xFFFFFFFF);
  
  /// Light gray variant for inset panels
  static const Color lightSurfaceVariant = Color(0xFFF1F3F5);
  
  /// Near-black primary text
  static const Color lightTextPrimary = Color(0xFF1F2329);
  
  /// Medium gray secondary text
  static const Color lightTextSecondary = Color(0xFF6B7280);
  
  /// Light gray disabled text
  static const Color lightTextDisabled = Color(0xFF9AA1AB);
  
  /// Light borders and dividers
  static const Color lightBorder = Color(0xFFE9ECEF);
  
  // ============================================================================
  // DARK THEME COLORS
  // ============================================================================
  
  /// Softer blue for dark mode
  static const Color darkPrimary = Color(0xFF3B82F6);
  
  /// Same secondary gray
  static const Color darkSecondary = Color(0xFF6C757D);
  
  /// Very dark background
  static const Color darkBackground = Color(0xFF0F1115);
  
  /// Dark surface for cards
  static const Color darkSurface = Color(0xFF171A21);
  
  /// Darker variant for inset panels
  static const Color darkSurfaceVariant = Color(0xFF1F242D);
  
  /// Off-white primary text
  static const Color darkTextPrimary = Color(0xFFE6E8EB);
  
  /// Medium gray secondary text (same as light)
  static const Color darkTextSecondary = Color(0xFF9AA1AB);
  
  /// Darker gray disabled text
  static const Color darkTextDisabled = Color(0xFF6B7280);
  
  /// Dark borders
  static const Color darkBorder = Color(0xFF2A2F3A);
  
  // ============================================================================
  // SEMANTIC COLORS (adjust brightness per theme)
  // ============================================================================
  
  /// Success green (light theme)
  static const Color success = Color(0xFF10B981);
  
  /// Success green (dark theme)
  static const Color successDark = Color(0xFF34D399);
  
  /// Warning amber (light theme)
  static const Color warning = Color(0xFFF59E0B);
  
  /// Warning amber (dark theme)
  static const Color warningDark = Color(0xFFFBBF24);
  
  /// Error red (light theme)
  static const Color error = Color(0xFFEF4444);
  
  /// Error red (dark theme)
  static const Color errorDark = Color(0xFFF87171);
  
  /// Info blue (light theme)
  static const Color info = Color(0xFF3B82F6);
  
  /// Info blue (dark theme)
  static const Color infoDark = Color(0xFF60A5FA);
}
