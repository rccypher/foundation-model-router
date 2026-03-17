# Analytics Data Interpretation Guide

**Purpose:** Understand and act on analytics metrics effectively
**Date:** March 16, 2026
**Audience:** Product managers, data analysts, engineers

---

## Quick Reference

### Key Metrics at a Glance

| Metric | Good Range | Action Level | Critical |
|--------|-----------|-------------|----------|
| Approval Rate | 70-85% | <70% | <30% |
| Avg Confidence | 75-90% | <70% | <40% |
| Verification Velocity | >10/day | 5-10/day | <1/day |
| Rework Rate | <15% | 15-25% | >30% |
| Quality Score | >0.75 | 0.60-0.75 | <0.60 |

---

## Table of Contents

1. [Understanding Each Metric](#understanding-each-metric)
2. [Common Patterns and Causes](#common-patterns-and-causes)
3. [Correlation Analysis](#correlation-analysis)
4. [Root Cause Analysis Framework](#root-cause-analysis-framework)
5. [Action Plans](#action-plans)
6. [Reporting Guidelines](#reporting-guidelines)

---

## Understanding Each Metric

### 1. Approval Rate

**Definition:** Percentage of verification decisions resulting in approval

**Calculation:** (Approved Count / Total Decisions) × 100

**What It Means:**
- 85%+: High confidence in data quality, good system performance
- 70-85%: Healthy baseline, acceptable rejection rate
- 60-70%: Below target, investigate quality issues
- <60%: Critical - potential system failure or data quality problem

**Interpretation Guide:**

```
Current: 65% | Target: 75%

Gap Analysis:
- Missing target by 10 percentage points
- Would need to convert 6-7 rejects to approvals per 100
- Current velocity 10/day → need to improve 1 item/day

Potential Causes:
❌ Data quality degradation
❌ System changes (new extraction method)
❌ More difficult source data
✓ Expected seasonal variation
✓ Stricter verification standards
```

**Actions by Range:**

| Rate | Action | Timeline |
|------|--------|----------|
| >80% | Monitor | Ongoing |
| 70-80% | Review | Weekly |
| 60-70% | Investigate | Daily |
| <60% | Escalate | Immediate |

### 2. Average Confidence

**Definition:** Mean confidence score across all verified relationships

**Range:** 0.0 (very uncertain) to 1.0 (very certain)

**What It Means:**
- 0.85+: High model accuracy, reliable extractions
- 0.70-0.85: Good accuracy, acceptable variance
- 0.60-0.70: Moderate accuracy, more manual review needed
- <0.60: Low accuracy, system needs improvement

**Interpreting Changes:**

```
Week 1: 0.78 confidence
Week 2: 0.74 confidence (-0.04)

Interpretation:
- 5.1% decline (normal daily variation ~1-2%)
- Could indicate:
  • Different data sources
  • Model drift
  • Seasonal change

Response:
1. Check data source distribution
2. Review extraction method performance
3. Identify any system changes
4. Prepare for trend continuation
```

**Confidence by Extraction Method:**

```
Method          Confidence    Volume    Status
═══════════════════════════════════════════════
AI Inference    0.82          60%       ✓ Good
Heuristic       0.71          25%       ⚠ Fair
User Defined    0.68          15%       ⚠ Needs Help

Insights:
- AI performing best (expected)
- Heuristic acceptable for coverage
- User-defined method needs training

Action: Retrain user-defined method
```

### 3. Verification Velocity

**Definition:** Number of relationships verified per day

**Calculation:** Verification Events / Time Period (days)

**What It Means:**
- 20+/day: High throughput, excellent productivity
- 10-20/day: Healthy baseline, good progress
- 5-10/day: Slower pace, potential bottleneck
- <1/day: Critical - verification stalled

**Velocity Trends Over Time:**

```
Week  Velocity  Trend    Status
════════════════════════════════
W1    12/day    ↑ +2%    Good
W2    11/day    ↑ +1%    Good
W3    10/day    ↓ -9%    Caution
W4    8/day     ↓ -20%   Alert

Diagnosis Options:
1. Resource depletion (staff turnover?)
2. Data complexity increased (harder items?)
3. System performance degraded (slow queries?)
4. Seasonal pattern (expected variation?)

Investigation Steps:
□ Check staffing changes
□ Review item complexity metrics
□ Profile database queries
□ Compare to historical patterns
```

### 4. Rework Rate

**Definition:** Percentage of items requiring revision/rejection

**Calculation:** (Rejection Count / Total Items) × 100

**What It Means:**
- <10%: Excellent accuracy, minimal corrections needed
- 10-20%: Normal range, expected rejection rate
- 20-30%: Elevated, review quality controls
- >30%: Critical issue, stop and investigate

**Rework Pattern Analysis:**

```
Item Type        Rework %     Root Cause
═════════════════════════════════════════════
manages          8%           ✓ Stable
employed_by      12%          ✓ Normal
knows            18%          ⚠ Watch
located_in       25%          ❌ Investigate
owns             32%          ❌ Critical

Action Plan:
1. Review "owns" relationship extractions
2. Check if new extraction method introduced
3. Compare to historical performance
4. Consider adding validation rules
5. May need dataset quality improvement
```

---

## Common Patterns and Causes

### Pattern 1: Sudden Drop in Approval Rate

```
Timeline:
Mar 14: 78% approval → Normal ✓
Mar 15: 62% approval → Drop ❌
Mar 16: 58% approval → Worsening ❌

Probable Causes (Check In Order):
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
1. System Change (Most Likely)
   □ New extraction method deployed?
   □ Database query changed?
   □ New data source activated?

2. Data Quality Issue
   □ Incoming data source degraded?
   □ Different entity types being processed?
   □ Data format changed?

3. Human Factor
   □ Staff changes/training?
   □ New approval guidelines?
   □ Reviewer fatigue?

4. Operational Issue
   □ System bug introduced?
   □ Hardware resources exhausted?
   □ Integration failure?

Investigation Steps:
1. Roll back recent deployments
2. Compare current vs previous data samples
3. Check system logs for errors
4. Interview reviewers about changes
5. Monitor next 4 hours for recovery
```

### Pattern 2: Gradual Decline

```
Timeline:
Week 1: 80% approval
Week 2: 78% approval (-2.5%)
Week 3: 75% approval (-3.8%)
Week 4: 71% approval (-5.3%)

Indicates Gradual Drift:
- Not catastrophic, but concerning trend
- Typical of model/process degradation
- May indicate seasonal factor

Root Causes:
• Data distribution shift over time
• Model confidence recalibration
• Reviewer skill/training changes
• Increasing data complexity
• System load increases

Recommended Response:
1. Set threshold alert at 70%
2. Plan investigation for next week
3. Prepare rollback/rollforward plan
4. Document baseline metrics
5. Consider A/B test for new approach
```

### Pattern 3: High Variance/Volatility

```
Daily Rates:
Mon: 82%
Tue: 71%
Wed: 85%
Thu: 68%
Fri: 79%

Analysis:
- Average: 77% (appears healthy)
- But: High daily variation (17% spread)
- Pattern: Inconsistent quality

Indicates:
❌ Unstable process
❌ Inconsistent data
❌ Reviewer dependency
❌ System reliability issue

Investigations:
□ Check reviewer consistency (who did what?)
□ Look for time-of-day patterns
□ Review data source consistency
□ Check system resource usage
□ Identify which items are problematic

Expected Resolution:
- Process standardization (1-2 weeks)
- Automation improvements (2-4 weeks)
- System stability gains (ongoing)
```

### Pattern 4: Inverse Relationship (Approval ↑, Confidence ↓)

```
Approval: 85% (improved ✓)
Confidence: 0.68 (declined ✗)

RED FLAG: These should correlate

Possible Causes:
❌ Threshold changed (accepting lower quality)
❌ New low-confidence data source added
❌ Approval standards lowered
❌ Model confidence miscalibrated

Action Required:
1. Investigate confidence calculation
2. Check approval decision criteria
3. Review new data sources
4. May need model retraining
5. Verify no quality compromise
```

---

## Correlation Analysis

### Understanding Metric Relationships

```
Metric Pair           Correlation    Interpretation
═════════════════════════════════════════════════════
Approval ↔ Confidence  Positive       Higher confidence
                                      → More approvals

Velocity ↔ Approval    Neutral/Neg    Higher speed
                                      → Lower accuracy
                                      (trade-off)

Confidence ↔ Volume    Negative       More items
                                      → Lower avg confidence
                                      (selection effect)

Velocity ↔ Confidence  Varies         Time pressure affects
                                      quality (depends on
                                      team capability)
```

### Multi-Metric Diagnostics

```
Scenario 1: Low Approval + Low Confidence + Low Velocity
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Diagnosis: System Degradation
Severity: CRITICAL
Likely Cause: System outage, major bug, or data quality collapse
Action: Immediate escalation, rollback plan

Scenario 2: High Approval + High Confidence + Low Velocity
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Diagnosis: Quality > Throughput Mode
Severity: NORMAL
Likely Cause: Intentional quality focus, manual review mode
Action: Monitor for throughput, assess business impact

Scenario 3: Low Approval + High Confidence + High Velocity
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Diagnosis: ANOMALOUS - Conflicting signals
Severity: HIGH
Likely Cause: Metrics calculation error, data issue, threshold problem
Action: Verify data integrity, check metric calculations

Scenario 4: High Approval + High Confidence + High Velocity
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Diagnosis: Optimal Performance
Severity: NONE
Likely Cause: System operating excellently
Action: Maintain status, investigate if sustainable
```

---

## Root Cause Analysis Framework

### 5-Why Analysis Process

```
Problem Statement:
"Approval rate dropped from 78% to 62% in one day"

Why 1: What changed yesterday?
→ New extraction method deployed

Why 2: Why did new method perform worse?
→ Training data was from different source

Why 3: Why was training data different?
→ Process didn't include source validation

Why 4: Why wasn't source validation required?
→ Requirement was missed in specification

Why 5: Why was requirement missed?
→ No data quality checklist in deployment process

Root Cause: Missing validation process
Solution: Add mandatory data quality checks before deployment
Prevention: Code review policy requiring data checks
```

### Fishbone Diagram (Cause Categories)

```
                    Equipment  Process   People
                       |          |        |
                       |     _____|____    |
                       |    |         |    |
                   Bug? | Method? | Training?
                       |    |     |    |
                       ✗____●_____×____
                            |
                       Low Approval
                            |
                       _____|_____
                      |     |     |
                    Data?  Env? User?
                      |     |     |
                  Source? Version? Fatigue?
```

---

## Action Plans

### When Approval Rate < 70%

```
Timeline    Action                          Owner      Status
═════════════════════════════════════════════════════════════
Immediate   Alert on-call engineer         On-Call    [_]
            Identify changed items         Data QA    [_]
            Compare to baseline            Engineering [_]

Within 1hr  Review recent deployments      DevOps     [_]
            Check system logs              Engineering [_]
            Interview 5 recent reviewers   PM         [_]

Within 4hr  Determine root cause           RCA Team   [_]
            Prepare rollback/rollforward   DevOps     [_]
            Implement temporary fix        Engineering [_]

Within 8hr  Deploy fix                     DevOps     [_]
            Verify improvement             QA         [_]
            Document incident              PM         [_]

Within 48hr Full post-mortem              PM         [_]
            Process improvement            Engineering [_]
            Implement prevention           Team       [_]
```

### When Confidence < 70% (Sustained)

```
Step 1: Understand the Baseline
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Question: Has this improved before?
- If yes: What was done? Can we repeat?
- If no: Is this expected given data?

Step 2: Analyze Components
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
By Relationship Type:
  - Which types perform well?
  - Which types are weak?

By Extraction Method:
  - Which methods are most confident?
  - Which need improvement?

By Data Source:
  - Different sources have different quality?

Step 3: Identify Opportunities
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Option A: Improve weak areas
  - Investment: Medium
  - Timeline: 2-4 weeks
  - Payoff: +5-10% confidence

Option B: Focus on high-confidence types
  - Investment: Low
  - Timeline: 1 week
  - Payoff: Faster processing

Option C: Model retraining
  - Investment: High
  - Timeline: 4-8 weeks
  - Payoff: +10-20% confidence

Step 4: Plan Implementation
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Choose option, assign owner, set milestones
```

### When Velocity < 5/day

```
Investigation Checklist:
━━━━━━━━━━━━━━━━━━━━━━━━

Resource Issues:
□ Staff available? Check calendar/status
□ System performance? Check query latencies
□ Data availability? Check source connectivity
□ Tool availability? Check service uptime

Process Issues:
□ Review process too strict? (Long approval loop)
□ Bottleneck in workflow? (Where do items queue?)
□ Batch processing delays? (Accumulating?)
□ Manual steps? (Can automate?)

Data Issues:
□ Incoming volume reduced? (Check source)
□ Data quality issues? (More rejections)
□ Complexity increased? (Longer reviews)
□ Duplicate handling? (Processing same items)

Typical Fixes by Root Cause:
━━━━━━━━━━━━━━━━━━━━━━━━━━━

Resource: Hire temp staff, add shifts
Process: Streamline approval, automate
Data: Fix source, improve quality, simplify
System: Optimize queries, add caching
```

---

## Reporting Guidelines

### Executive Summary Format

```
ANALYTICS REPORT - WEEK OF MAR 16, 2026

Performance Snapshot:
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Metric              Current   Target   Status
────────────────────────────────────────────
Approval Rate       76%       75%      ✓ Good
Avg Confidence      0.78      0.75     ✓ Good
Weekly Velocity     82        100      ⚠ Watch
Quality Score       0.76      0.75     ✓ Good

Key Insights:
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
• Approval rate stable, slight improvement
• Confidence remains strong
• Velocity dip due to data source issue (resolved)
• Overall quality metrics healthy

Risks & Mitigations:
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
• Velocity decline: Investigating upstream sources
  → Monitor daily, escalate if <50/week

Recommendations:
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
1. Continue current approach (metrics healthy)
2. Complete velocity investigation by Mar 20
3. Plan capacity review for Q2
```

### Detailed Technical Report

```
1. CURRENT STATE ANALYSIS
   • Data collection: 1,250 events this week
   • Processing latency: 85ms (target <100ms)
   • Cache hit rate: 92% (target >90%)

2. METRIC TRENDS
   [Graphs showing 4-week trends]

3. ANOMALIES DETECTED
   • None significant (all within ±2σ)

4. GOAL PROGRESS
   • Approval target: 76% vs 75% goal ✓
   • Confidence target: 0.78 vs 0.75 goal ✓
   • Velocity target: 82 vs 100 items/week ⚠

5. OPERATIONAL METRICS
   • Database size: 125MB (growth rate: 2MB/week)
   • Archive rate: 50 items/day (retention policy)
   • Export volume: 8 exports this week

6. RECOMMENDATIONS
   [Prioritized action items with owners]
```

---

## Advanced Interpretation

### Predicting Trends

```
Current Trend: Confidence declining 0.02/week

Forecast (7 days):
   Confidence: 0.78 → 0.76 → 0.74

Risk Assessment:
   If trend continues → Below 0.70 target in 4 weeks
   Probability: 75% without intervention
   Impact: Approval rate would drop to ~65%

Recommended Action:
   Proactive: Investigate and fix root cause now
   Timeline: Complete analysis within 1 week
   Contingency: Prepare rollback plan
```

### Segmentation Analysis

```
Approval Rate by User:
   Senior Analyst: 92% (excellent)
   Regular Analyst: 74% (good)
   New Analyst: 58% (needs training)

Action:
   1. Pair new analyst with senior for training
   2. Document best practices from senior
   3. Revisit after 2 weeks

Approval Rate by Type:
   manages: 82% (good)
   employed_by: 76% (good)
   knows: 58% (problem area)

Action:
   1. Review "knows" relationship patterns
   2. Identify why it's harder
   3. Consider separate handling process
```

---

## Conclusion

### Key Takeaways

1. **Context Matters:** No metric exists in isolation
2. **Investigate Changes:** New patterns always have causes
3. **Act Proportionally:** Response should match severity
4. **Document Everything:** Builds institutional knowledge
5. **Prevent Recurrence:** Root cause fixes > quick fixes

### Decision Tree for Common Scenarios

```
Metric Alert Triggered?
  ├─ Yes, sudden drop (>10% change)
  │   ├─ Approval rate: CRITICAL, investigate immediately
  │   ├─ Confidence: HIGH, plan investigation
  │   └─ Velocity: MEDIUM, monitor and review
  │
  ├─ Yes, gradual decline (>5% /week)
  │   ├─ Plan investigation: 1-2 days
  │   ├─ Prepare rollback: Have option ready
  │   └─ Consider A/B test: Test fix before full rollout
  │
  └─ Yes, high volatility (daily swings >10%)
      ├─ Identify source of variance
      ├─ Reduce variance: Standardize process
      └─ If can't reduce: May be expected (e.g., day-of-week effect)
```

---

**Version:** 2.0
**Status:** ✅ Complete
**Last Updated:** March 16, 2026
