import assert from 'node:assert/strict';
import test from 'node:test';

import {
  recordRequestStage,
  RequestPerformanceTelemetry,
  withRequestPerformanceTelemetry,
} from '../dist/performance_telemetry.js';

test('request telemetry records one correlation id and privacy-safe model counters', () => {
  const records = [];
  const telemetry = new RequestPerformanceTelemetry(
    'phase2b2-request-1',
    (record) => records.push(JSON.parse(record)),
  );

  withRequestPerformanceTelemetry(telemetry, () => {
    recordRequestStage('provider_model_call_succeeded', 1200, {
      providerStage: 'answer_generation',
      providerModel: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      stageStatus: 'succeeded',
      attemptedModelCalls: 1,
      successfulModelCalls: 1,
      failedModelCalls: 0,
      timedOutModelCalls: 0,
      retriedModelCalls: 0,
      question: 'private prompt',
      answer: 'private answer',
      authorization: 'Bearer secret',
    });
    telemetry.finish('completed');
  });

  const record = records[0];
  assert.equal(record.requestId, 'phase2b2-request-1');
  assert.equal(record.stages[0].attemptedModelCalls, 1);
  assert.equal(record.stages[0].successfulModelCalls, 1);
  assert.equal(record.stages[0].failedModelCalls, 0);
  assert.equal(record.stages[0].timedOutModelCalls, 0);
  assert.equal(record.stages[0].retriedModelCalls, 0);
  assert.equal(record.stages[0].providerModel, 'nvidia/nemotron-3.5-lightning-30b-a3b');
  assert.equal(record.stages[0].stageStatus, 'succeeded');
  assert.doesNotMatch(JSON.stringify(record), /private prompt/);
  assert.doesNotMatch(JSON.stringify(record), /private answer/);
  assert.doesNotMatch(JSON.stringify(record), /Bearer secret/);
});

test('skipped stages are represented by explicit status and not zero-duration success', () => {
  const records = [];
  const telemetry = new RequestPerformanceTelemetry(
    'phase2b2-request-2',
    (record) => records.push(JSON.parse(record)),
  );

  withRequestPerformanceTelemetry(telemetry, () => {
    recordRequestStage('task_planner', undefined, {
      stageStatus: 'skipped',
      attemptedModelCalls: 0,
    });
    telemetry.finish('completed');
  });

  assert.equal(records[0].stages[0].stageStatus, 'skipped');
  assert.equal(records[0].stages[0].durationMs, undefined);
  assert.equal(records[0].stages[0].attemptedModelCalls, 0);
});

test('failed and timed-out provider outcomes are counted distinctly', () => {
  const records = [];
  const telemetry = new RequestPerformanceTelemetry(
    'phase2b2-request-3',
    (record) => records.push(JSON.parse(record)),
  );

  withRequestPerformanceTelemetry(telemetry, () => {
    recordRequestStage('provider_model_call_failed', 30000, {
      providerStage: 'answer_review',
      providerModel: 'nvidia/nemotron-3.5-lightning-30b-a3b',
      stageStatus: 'timed_out',
      attemptedModelCalls: 1,
      successfulModelCalls: 0,
      failedModelCalls: 0,
      timedOutModelCalls: 1,
      retriedModelCalls: 0,
    });
    telemetry.finish('failed');
  });

  assert.equal(records[0].status, 'failed');
  assert.equal(records[0].stages[0].stageStatus, 'timed_out');
  assert.equal(records[0].stages[0].timedOutModelCalls, 1);
  assert.equal(records[0].stages[0].failedModelCalls, 0);
});
