const storeNames = ["decks", "assets", "drafts"] as const;
export type StoreName = (typeof storeNames)[number];

function open(): Promise<IDBDatabase> {
    return new Promise((resolve, reject) => {
        const request = indexedDB.open("cuedeck", 2);
        request.onupgradeneeded = () => {
            const { result: database } = request;
            for (const name of storeNames) {
                if (!database.objectStoreNames.contains(name)) database.createObjectStore(name);
            }
        };
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
    });
}

/** Runs one transaction in this browser's database and returns the result of the request from `work`. */
export async function transact<T>(
    mode: IDBTransactionMode,
    stores: StoreName[],
    work: (store: (name: StoreName) => IDBObjectStore) => IDBRequest,
): Promise<T> {
    const database = await open();
    try {
        return await new Promise<T>((resolve, reject) => {
            const transaction = database.transaction(stores, mode);
            const request = work((name) => transaction.objectStore(name));
            transaction.oncomplete = () => resolve(request.result);
            transaction.onerror = transaction.onabort = () => reject(transaction.error);
        });
    } finally {
        database.close();
    }
}
