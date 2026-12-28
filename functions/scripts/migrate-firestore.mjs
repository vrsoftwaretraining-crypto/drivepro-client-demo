import fs from 'node:fs/promises';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import path from 'node:path';

const [mode, filePath] = process.argv.slice(2);
const collections = [
  'users','students','instructors','public_instructors','vehicles','public_vehicles','lessons',
  'attendance','payments','schedule_slots','booking_requests','locations','expenses',
  'instructor_payouts','reminders','security_questions','recovery','login_index','school_settings',
  'success_stories','call_enquiries','call_automation_settings','notification_logs','public_info','system'
];
function encode(v) {
  if (v instanceof Timestamp) return { __driveproTimestamp:true, seconds:v.seconds, nanoseconds:v.nanoseconds };
  if (Array.isArray(v)) return v.map(encode);
  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k,x])=>[k,encode(x)]));
  return v;
}
function decode(v) {
  if (Array.isArray(v)) return v.map(decode);
  if (v && typeof v === 'object') {
    if (v.__driveproTimestamp === true) return new Timestamp(Number(v.seconds),Number(v.nanoseconds));
    return Object.fromEntries(Object.entries(v).map(([k,x])=>[k,decode(x)]));
  }
  return v;
}
if (!['export','import'].includes(mode) || !filePath) {
  console.error('Usage: node scripts/migrate-firestore.mjs export <backup.json> | import <backup.json>');
  process.exit(2);
}
const projectId = process.env.FIREBASE_PROJECT_ID;
if (!projectId || !process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error('Set FIREBASE_PROJECT_ID and GOOGLE_APPLICATION_CREDENTIALS to a service-account JSON file.');
  process.exit(2);
}
initializeApp({ credential:applicationDefault(), projectId });
const db=getFirestore();
if(mode==='export') {
  const data={schemaVersion:1,projectId,createdAt:new Date().toISOString(),collections:{}};
  for(const name of collections){
    const snap=await db.collection(name).get();
    data.collections[name]=snap.docs.map(d=>({id:d.id,data:encode(d.data())}));
    console.log(`Exported ${snap.size} ${name}`);
  }
  const bucket=getStorage().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined);
  const [objects]=await bucket.getFiles();
  const assetsDir=`${filePath}.assets`;
  const manifest=[];
  for(const object of objects){if(object.name.startsWith('backups/'))continue;const target=path.join(assetsDir,object.name);await fs.mkdir(path.dirname(target),{recursive:true});const [bytes]=await object.download();await fs.writeFile(target,bytes);const [meta]=await object.getMetadata();manifest.push({name:object.name,metadata:{contentType:meta.contentType,cacheControl:meta.cacheControl,metadata:meta.metadata??{}}});}
  data.storageObjects=manifest;
  await fs.writeFile(filePath,JSON.stringify(data));
  console.log(`Exported ${manifest.length} Storage objects.`);
  console.log(`Export complete: ${filePath}`);
} else {
  const data=JSON.parse(await fs.readFile(filePath,'utf8'));
  if(data.schemaVersion!==1 || !data.collections) throw new Error('Unsupported DrivePro backup schema.');
  let count=0;
  for(const name of collections){
    const rows=data.collections[name]??[];
    for(let i=0;i<rows.length;i+=400){
      const batch=db.batch();
      for(const row of rows.slice(i,i+400)){ if(!row.id)continue; batch.set(db.collection(name).doc(row.id),decode(row.data),{merge:true}); count++; }
      await batch.commit();
    }
    console.log(`Imported ${rows.length} ${name}`);
  }
  const bucket=getStorage().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined);
  const assetsDir=`${filePath}.assets`;
  for(const item of data.storageObjects??[]){const objectName=typeof item==='string'?item:item.name;const local=path.join(assetsDir,objectName);const bytes=await fs.readFile(local);const metadata=typeof item==='string'?{}:(item.metadata??{});await bucket.file(objectName).save(bytes,{resumable:false,metadata:{contentType:metadata.contentType,cacheControl:metadata.cacheControl,metadata:metadata.metadata}});}
  console.log(`Import complete: ${count} documents and ${(data.storageObjects??[]).length} Storage objects merged into ${projectId}.`);
}
