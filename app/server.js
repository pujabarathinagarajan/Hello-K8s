#!/usr/bin/env node
'use strict';

const express = require('express');
const Redis = require('ioredis');
const os = require('os');

const PORT = process.env.PORT || 8080;
const REDIS_HOST = process.env.REDIS_HOST || 'localhost';
const REDIS_PORT = parseInt(process.env.REDIS_PORT || '6379', 10);
const REDIS_PASSWORD = process.env.REDIS_PASSWORD || '';

// Config from ConfigMap/Secret (injected by K8s)
const GREETING = process.env.GREETING || 'Hello from pod';
const ENV_NAME = process.env.ENV_NAME || 'local';

const app = express();
app.disable('x-powered-by');

let redis;
const COUNTER_KEY = 'hello-k8s:counter';

function getRedis() {
  if (redis) return redis;
  const opts = { host: REDIS_HOST, port: REDIS_PORT, retryStrategy: () => 2000 };
  if (REDIS_PASSWORD) opts.password = REDIS_PASSWORD;
  redis = new Redis(opts);
  redis.on('error', (err) => console.error('Redis error:', err.message));
  return redis;
}

// GET / → "Hello from pod {hostname}"
app.get('/', (req, res) => {
  const hostname = os.hostname();
  res.type('text/plain').send(`${GREETING} ${hostname}`);
});

// GET /healthz → readiness/liveness
app.get('/healthz', (req, res) => {
  res.status(200).json({ status: 'ok', hostname: os.hostname(), ts: new Date().toISOString() });
});

// GET /counter → increment and return value from Redis
app.get('/counter', async (req, res) => {
  try {
    const r = getRedis();
    const value = await r.incr(COUNTER_KEY);
    res.json({ counter: value, hostname: os.hostname() });
  } catch (err) {
    res.status(503).json({ error: 'Redis unavailable', message: err.message });
  }
});

// GET /config → show config from ConfigMap/Secret (non-sensitive only in response)
app.get('/config', (req, res) => {
  res.json({
    GREETING,
    ENV_NAME,
    REDIS_HOST,
    REDIS_PORT,
    PORT,
    hostname: os.hostname(),
    // Don't echo REDIS_PASSWORD
  });
});

// GET /crash → exit process to test K8s restart behavior
app.get('/crash', (req, res) => {
  res.status(200).send('Exiting in 1s...');
  setTimeout(() => process.exit(1), 1000);
});

// GET /stress → spike CPU for HPA testing
app.get('/stress', (req, res) => {
  const durationMs = Math.min(parseInt(req.query.sec || '10', 10) * 1000, 60000);
  const end = Date.now() + durationMs;
  res.type('text/plain').send(`Stressing CPU for ${durationMs / 1000}s...`);
  const stress = () => {
    if (Date.now() >= end) return;
    let x = 0;
    for (let i = 0; i < 1e7; i++) x += Math.sqrt(i);
    setImmediate(stress);
  };
  stress();
});

const server = app.listen(PORT, () => {
  console.log(`Hello K8s API listening on port ${PORT}, hostname=${os.hostname()}`);
});

process.on('SIGTERM', () => {
  server.close(() => {
    if (redis) redis.quit();
    process.exit(0);
  });
});
