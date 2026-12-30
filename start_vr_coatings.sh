#!/bin/bash
set -e

echo ">>> Starting Qdrant Docker..."
docker run -d -p 6333:6333 -p 6334:6334 \
  -v /home/vr-coatings/backend/storage:/storage:ro \
  -v /home/vr-coatings/qdrant_data:/qdrant/storage \
  --name vr_coatings_qdrant qdrant/qdrant
sleep 5

cd /home/vr-coatings/Desktop/website_V2/backend && \
/home/vr-coatings/miniconda3/envs/web-env/bin/python -c "
from qdrant_client import QdrantClient
from qdrant_client.models import Distance, VectorParams, SparseVectorParams
client = QdrantClient(url='http://localhost:6333')
client.create_collection(
    collection_name='vr_coatings_knowledge',
    vectors_config={'dense': VectorParams(size=384, distance=Distance.COSINE)},
    sparse_vectors_config={'sparse': SparseVectorParams()}
)
print('✅ Qdrant collection created')
"

cd /home/vr-coatings/Desktop/website_V2/backend && \
/home/vr-coatings/miniconda3/envs/web-env/bin/python << 'PYEOF' > /tmp/ingest.log 2>&1 &
from pathlib import Path
from app.rag.ingestion.ingestion_service import IngestionService
from app.rag.embeddings.dense import DenseEmbeddingService
from app.rag.embeddings.sparse import SparseEmbeddingService
from app.rag.vectorstore.qdrant_store import QdrantStore
from app.rag.vectorstore.document_registry import DocumentRegistry as DR
import asyncio
async def run():
    qdrant = QdrantStore()
    dense = DenseEmbeddingService()
    sparse = SparseEmbeddingService()
    registry = DR(qdrant_store=qdrant)
    service = IngestionService(qdrant_store=qdrant, dense=dense, sparse=sparse, document_registry=registry)
    kb_path = Path("/home/vr-coatings/Desktop/website_V2/backend/storage/knowledge/VR_Coatings_RAG_Monolithic_Knowledge_Base.txt")
    result = await service.ingest_company(kb_path)
    print(f'Ingestion: {result}')
asyncio.run(run())
PYEOF

echo ">>> Starting Backend API..."
cd /home/vr-coatings/Desktop/website_V2/backend && \
nohup /home/vr-coatings/miniconda3/envs/web-env/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 >> /tmp/backend.log 2>&1 &
sleep 2
curl -s http://localhost:8000/health

echo ">>> Starting Frontend UI..."
cd /home/vr-coatings/Desktop/website_V2/frontend && \
nohup npm run dev >> /tmp/frontend.log 2>&1 &
sleep 5
echo "✅ VR Coatings Stack is NOW RUNNING!"
echo "   Qdrant: http://localhost:6333"
echo "   Backend: http://localhost:8000/api/v1/chat"
echo "   Frontend: http://localhost:3000"