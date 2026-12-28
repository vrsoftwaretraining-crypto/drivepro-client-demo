/** Provider-neutral persistence contract. Business modules must depend on this contract, never SDKs. */
export type JsonMap = Record<string, unknown>;
export interface RecordQuery {
  id?: string;
  schoolId?: string;
  ownerId?: string;
  locationId?: string;
  limit?: number;
  offset?: number;
  activeOnly?: boolean;
  sortBy?: 'createdAt' | 'updatedAt';
  sortDirection?: 'asc' | 'desc';
}
export interface DatabaseProvider {
  get(collection: string, id: string): Promise<JsonMap | null>;
  list(collection: string, query: RecordQuery): Promise<Array<{ id: string; data: JsonMap }>>;
  create(collection: string, data: JsonMap, id?: string): Promise<string>;
  update(collection: string, id: string, data: JsonMap): Promise<void>;
  remove(collection: string, id: string): Promise<void>;
  recordPayment(input: { schoolId: string; studentId: string; amount: number; payment: JsonMap }): Promise<string>;
  health(): Promise<{ provider: string; ok: boolean }>;
}
export interface AuthPrincipal {
  uid: string;
  role: 'admin' | 'instructor' | 'student';
  schoolId: string;
  email?: string;
  locationId?: string;
}
export interface AuthProvider {
  verify(token: string): Promise<AuthPrincipal>;
}
