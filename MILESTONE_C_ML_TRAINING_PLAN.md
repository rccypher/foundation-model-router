# Milestone C: ML Training Integration - Implementation Plan

**Status:** Planning Phase
**Estimated Duration:** 2-3 weeks
**Parallel Effort:** Can run in parallel with D & E

---

## Overview

Use verification feedback to improve relationship extraction confidence and provide ML recommendations.

## Architecture

```
User Approves/Rejects Relationship
    ↓
VerificationFeedback created in database
    ↓
MLTrainingPipeline processes feedback
    ├─ Group by extraction method
    ├─ Group by relationship type
    ├─ Calculate success metrics
    └─ Generate recommendations
    ↓
Confidence Adjuster
    ├─ Auto-adjust future extractions
    ├─ Improve thresholds
    └─ Recommend relationship types to focus on
    ↓
User sees recommendations in UI
```

## Key Components

### 1. VerificationFeedback Model
- Store all user verification decisions
- Track confidence before/after
- Track extraction method
- Track relationship type

### 2. MLTrainingPipeline
- Process feedback in batches
- Calculate per-method success rates
- Calculate per-type success rates
- Generate confidence adjustments

### 3. ConfidenceAdjuster
- Auto-adjust extraction method confidence
- Update relationship type weights
- Suggest method improvements

### 4. RecommendationEngine
- Identify low-performing extraction methods
- Suggest relationship types to focus on
- Predict high-confidence relationships

## Implementation Tasks

- [ ] Create VerificationFeedback model
- [ ] Extend RelationshipStore to track feedback
- [ ] Create MLTrainingPipeline actor
- [ ] Implement confidence adjustment algorithm
- [ ] Create RecommendationEngine
- [ ] Add feedback to verification workflow
- [ ] Create training dashboard UI
- [ ] Write E2E tests (15+ tests)
- [ ] Document ML algorithm
- [ ] Create user guide

## Success Metrics

- ✅ 20% improvement in relationship confidence accuracy
- ✅ 50+ feedback records collected and processed
- ✅ Recommendations generated for extraction methods
- ✅ Auto-adjustment of confidence working
- ✅ 15+ E2E tests passing
- ✅ Zero regressions in existing tests

---

## Expected Outcomes

- Feedback-driven ML model
- Auto-improving relationship extraction
- Confidence recommendations
- Training dashboard
- 20-30% improvement in graph quality
