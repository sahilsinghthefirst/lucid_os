"""LucidOS backend: the Linux-safe decision core of the spatial workstation.

This package contains everything that must be correct and testable without a
Mac: the tool registry, safety guard, layout engine, model provider
abstraction, notes formatting, and input event normalization.

Real desktop side effects belong to the macOS app, never to this package.
"""

__version__ = "0.1.0"
