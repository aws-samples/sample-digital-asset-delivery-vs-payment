#!/usr/bin/env node
import 'source-map-support/register';
import * as cdk from 'aws-cdk-lib';
import { ClearSettleStack } from '../lib/clearsettle-stack';

const app = new cdk.App();

new ClearSettleStack(app, 'ClearSettleStack', {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: 'us-east-1',
  },
  tags: {
    DVP: 'yes',
  },
});
