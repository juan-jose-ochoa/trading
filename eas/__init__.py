"""
EAs (Expert Advisors) package.
Contains all trading strategy implementations.
"""

from eas.base_ea import BaseEA
from eas.simple_monitor_ea import SimpleMonitorEA

__all__ = ['BaseEA', 'SimpleMonitorEA']
