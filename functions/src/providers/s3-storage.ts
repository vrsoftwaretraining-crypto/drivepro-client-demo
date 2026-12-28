import { createHash, createHmac } from 'node:crypto';

function env(name: string): string { return (process.env[name] || '').trim(); }
function required(name: string): string {
  const value = env(name);
  if (!value) throw new Error(`${name} is required for STORAGE_PROVIDER=s3`);
  return value;
}
function awsEncode(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, c => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);
}
function hmac(key: Buffer | string, value: string): Buffer {
  return createHmac('sha256', key).update(value, 'utf8').digest();
}
export function isPublicS3Object(objectPath: string): boolean {
  return /\/(student-profile|instructor-profile|vehicle-image|success-story|school-logo|school-banner)\//.test(objectPath);
}
function bucketFor(objectPath: string): string {
  if (isPublicS3Object(objectPath) && env('S3_PUBLIC_BASE_URL') && !env('S3_PUBLIC_BUCKET')) {
    throw new Error('S3_PUBLIC_BUCKET is required when S3_PUBLIC_BASE_URL is configured; do not expose the private bucket.');
  }
  return isPublicS3Object(objectPath) ? (env('S3_PUBLIC_BUCKET') || required('S3_BUCKET')) : required('S3_BUCKET');
}
function endpointFor(objectPath: string): URL {
  const raw = isPublicS3Object(objectPath) ? (env('S3_PUBLIC_ENDPOINT') || required('S3_ENDPOINT')) : required('S3_ENDPOINT');
  const endpoint = new URL(raw);
  if (endpoint.protocol !== 'https:') throw new Error('S3 endpoints must use HTTPS');
  return endpoint;
}

/** Creates an S3-compatible SigV4 URL. Works with Cloudflare R2 and compatible S3 endpoints. */
export function presignS3Object(method: 'GET' | 'PUT', objectPath: string, expiresSeconds: number, contentType?: string): string {
  const endpoint = endpointFor(objectPath);
  const bucket = bucketFor(objectPath);
  const accessKey = required('S3_ACCESS_KEY_ID');
  const secretKey = required('S3_SECRET_ACCESS_KEY');
  const region = env('S3_REGION') || 'auto';
  const key = objectPath.split('/').map(awsEncode).join('/');
  const basePath = endpoint.pathname.replace(/\/$/, '');
  const canonicalUri = `${basePath}/${awsEncode(bucket)}/${key}`.replace(/\/+/g, '/');
  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);
  const scope = `${dateStamp}/${region}/s3/aws4_request`;
  const signedHeaders = contentType && method === 'PUT' ? 'content-type;host' : 'host';
  const canonicalHeaders = contentType && method === 'PUT'
    ? `content-type:${contentType.trim()}\nhost:${endpoint.host}\n`
    : `host:${endpoint.host}\n`;
  const query: Array<[string,string]> = [
    ['X-Amz-Algorithm','AWS4-HMAC-SHA256'],
    ['X-Amz-Credential',`${accessKey}/${scope}`],
    ['X-Amz-Date',amzDate],
    ['X-Amz-Expires',String(Math.min(Math.max(Math.floor(expiresSeconds),1),604800))],
    ['X-Amz-SignedHeaders',signedHeaders],
  ];
  const canonicalQuery = query.map(([k,v]) => [awsEncode(k),awsEncode(v)] as const)
    .sort((a,b) => a[0].localeCompare(b[0]))
    .map(([k,v]) => `${k}=${v}`).join('&');
  const canonicalRequest = [method,canonicalUri,canonicalQuery,canonicalHeaders,signedHeaders,'UNSIGNED-PAYLOAD'].join('\n');
  const canonicalHash = createHash('sha256').update(canonicalRequest).digest('hex');
  const signingString = ['AWS4-HMAC-SHA256',amzDate,scope,canonicalHash].join('\n');
  const kDate = hmac(`AWS4${secretKey}`, dateStamp);
  const kRegion = hmac(kDate, region);
  const kService = hmac(kRegion, 's3');
  const kSigning = hmac(kService, 'aws4_request');
  const signature = hmac(kSigning, signingString).toString('hex');
  const url = new URL(endpoint.toString());
  url.pathname = canonicalUri;
  for (const [k,v] of query) url.searchParams.set(k,v);
  url.searchParams.set('X-Amz-Signature', signature);
  return url.toString();
}

export function s3PublicUrl(objectPath: string): string | null {
  if (!isPublicS3Object(objectPath)) return null;
  const base = env('S3_PUBLIC_BASE_URL').replace(/\/$/, '');
  if (!base) return null;
  return `${base}/${objectPath.split('/').map(awsEncode).join('/')}`;
}
