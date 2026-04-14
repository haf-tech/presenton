# Local Testing Guide for OpenShift Changes

This guide explains how to test the OpenShift-compatible changes locally before deploying to OpenShift.

## Prerequisites

- Python 3.11+
- Node.js 20 LTS
- Docker (for container testing)
- LibreOffice (for document conversion)
- Chromium (for PDF generation)

## Quick Start: Run Unit Tests

The existing `test-local.sh` script runs all unit tests and verifies the build:

```bash
./test-local.sh
```

This will:
- Run FastAPI pytest tests
- Run Next.js lint and build
- Test Docker build
- Verify all changes work correctly

## Option 1: Test with Docker (Recommended)

This tests the exact same container that will run in OpenShift.

### Step 1: Build the Container

```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton

# Build the image
docker build -t presenton:test .
```

### Step 2: Run the Container

```bash
# Create a directory for data persistence
mkdir -p ./test_data

# Run with environment variables
docker run -it --rm \
  --name presenton-test \
  -p 3000:3000 \
  -p 8000:8000 \
  -p 8001:8001 \
  -v "$(pwd)/test_data:/app_data" \
  -e LLM=openai \
  -e OPENAI_API_KEY=your-api-key-here \
  -e OPENAI_MODEL=gpt-4o \
  -e IMAGE_PROVIDER=dall-e-3 \
  -e CAN_CHANGE_KEYS=true \
  -e CHROMA_DB_PATH=/app_data/chroma \
  -e CHROMA_MODEL_PATH=/app_data/chroma/models \
  -e NEXTJS_URL=http://localhost:3000 \
  presenton:test
```

### Step 3: Access the Application

Open your browser to: http://localhost:3000

### Step 4: Test Key Features

1. ✅ Create a presentation from a prompt
2. ✅ Upload a document and generate presentation
3. ✅ Test image generation
4. ✅ Export as PPTX
5. ✅ Export as PDF
6. ✅ Verify data persists (check ./test_data directory)

### Step 5: Verify Non-Root User

```bash
# In another terminal, check the user running the process
docker exec presenton-test whoami
# Should output: appuser

docker exec presenton-test id
# Should show: uid=1001(appuser) gid=1001(appuser)
```

### Step 6: Test Port Bindings

```bash
# Verify services are listening on 0.0.0.0
docker exec presenton-test netstat -tlnp 2>/dev/null | grep -E ':(3000|8000|8001)'
# Should show 0.0.0.0:3000, 0.0.0.0:8000, 0.0.0.0:8001
```

## Option 2: Test Without Docker (Development Mode)

This tests the code changes directly without containerization.

### Step 1: Setup Python Virtual Environment

```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton

# Create virtual environment
python3.11 -m venv venv

# Activate virtual environment
source venv/bin/activate

# Upgrade pip
pip install --upgrade pip
```

### Step 2: Install Python Dependencies

```bash
# Install FastAPI dependencies
pip install alembic aiohttp aiomysql aiosqlite asyncpg fastapi[standard] \
    pathvalidate pdfplumber chromadb sqlmodel \
    anthropic google-genai openai fastmcp dirtyjson

# Install docling with CPU-only PyTorch
pip install docling --extra-index-url https://download.pytorch.org/whl/cpu

# Install uvicorn for running the server
pip install uvicorn
```

### Step 3: Install Node.js Dependencies

```bash
# Install Next.js dependencies
cd servers/nextjs
npm install

# Build Next.js
npm run build

# Return to root
cd ../..
```

### Step 4: Setup Environment Variables

```bash
# Create .env file for testing
cat > .env << 'EOF'
# Application Paths
export APP_DATA_DIRECTORY=./app_data
export TEMP_DIRECTORY=/tmp/presenton
export CHROMA_DB_PATH=./app_data/chroma
export CHROMA_MODEL_PATH=./app_data/chroma/models
export NEXTJS_URL=http://localhost:3000

# Database
export DATABASE_URL=sqlite:///./app_data/fastapi.db
export MIGRATE_DATABASE_ON_STARTUP=true

# LLM Configuration (choose one)
export LLM=openai
export OPENAI_API_KEY=your-openai-api-key
export OPENAI_MODEL=gpt-4o

# Image Provider
export IMAGE_PROVIDER=dall-e-3

# Optional: Other providers
# export GOOGLE_API_KEY=your-google-key
# export GOOGLE_MODEL=models/gemini-2.0-flash
# export ANTHROPIC_API_KEY=your-anthropic-key
# export ANTHROPIC_MODEL=claude-3-5-sonnet-20241022
# export PEXELS_API_KEY=your-pexels-key

# Features
export CAN_CHANGE_KEYS=true
export DISABLE_ANONYMOUS_TRACKING=true
EOF

# Load environment variables
source .env
```

### Step 5: Create Data Directories

```bash
mkdir -p app_data/chroma/models
mkdir -p app_data/exports
mkdir -p app_data/uploads
mkdir -p app_data/images
mkdir -p /tmp/presenton
```

### Step 6: Start the Services

Open 3 terminal windows:

**Terminal 1 - FastAPI Backend:**
```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton
source venv/bin/activate
source .env

cd servers/fastapi
python server.py --port 8000 --reload false
```

**Terminal 2 - MCP Server:**
```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton
source venv/bin/activate
source .env

cd servers/fastapi
python mcp_server.py --port 8001
```

**Terminal 3 - Next.js Frontend:**
```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton
source .env

cd servers/nextjs
npm run start -- -H 0.0.0.0 -p 3000
```

### Step 7: Access the Application

Open your browser to: http://localhost:3000

### Step 8: Verify Changes

1. **Check Host Bindings:**
   ```bash
   # In a new terminal
   netstat -an | grep LISTEN | grep -E '(3000|8000|8001)'
   # Should show 0.0.0.0:3000, 0.0.0.0:8000, 0.0.0.0:8001
   ```

2. **Check ChromaDB Path:**
   ```bash
   ls -la app_data/chroma/
   # Should show ChromaDB files
   
   ls -la app_data/chroma/models/
   # Should show ONNX model files
   ```

3. **Test API Endpoints:**
   ```bash
   # Test FastAPI
   curl http://localhost:8000/docs
   
   # Test Next.js
   curl http://localhost:3000
   
   # Test MCP
   curl http://localhost:8001/mcp
   ```

## Option 3: Test with Docker Compose (Simulates OpenShift)

This simulates the OpenShift environment more closely.

### Step 1: Create Test Docker Compose

```bash
cd /Users/hafmachine/Documents/Data/workspaces/repos/ibm/genai_demos/03_testdata/presenton/original/presenton

cat > docker-compose.test.yml << 'EOF'
version: '3.8'

services:
  presenton:
    build:
      context: .
      dockerfile: Dockerfile
    ports:
      - "3000:3000"
      - "8000:8000"
      - "8001:8001"
    volumes:
      - ./test_data:/app_data
    environment:
      - APP_DATA_DIRECTORY=/app_data
      - TEMP_DIRECTORY=/tmp/presenton
      - CHROMA_DB_PATH=/app_data/chroma
      - CHROMA_MODEL_PATH=/app_data/chroma/models
      - NEXTJS_URL=http://localhost:3000
      - MIGRATE_DATABASE_ON_STARTUP=true
      - LLM=openai
      - OPENAI_API_KEY=${OPENAI_API_KEY}
      - OPENAI_MODEL=gpt-4o
      - IMAGE_PROVIDER=dall-e-3
      - CAN_CHANGE_KEYS=true
      - DISABLE_ANONYMOUS_TRACKING=true
    user: "1001:1001"  # Simulates OpenShift random UID
    security_opt:
      - no-new-privileges:true
    read_only: false
    tmpfs:
      - /tmp:mode=1777
EOF
```

### Step 2: Run with Docker Compose

```bash
# Set your API key
export OPENAI_API_KEY=your-api-key-here

# Start services
docker-compose -f docker-compose.test.yml up --build

# Or run in background
docker-compose -f docker-compose.test.yml up -d --build

# View logs
docker-compose -f docker-compose.test.yml logs -f

# Stop services
docker-compose -f docker-compose.test.yml down
```

## Testing Checklist

Use this checklist to verify all changes work correctly:

### Basic Functionality
- [ ] Application starts without errors
- [ ] All services (FastAPI, Next.js, MCP) are running
- [ ] Web interface is accessible
- [ ] Can create presentations from prompts
- [ ] Can upload documents
- [ ] Can generate presentations from documents

### OpenShift-Specific Changes
- [ ] Services bind to 0.0.0.0 (not 127.0.0.1)
- [ ] Container runs as non-root user (UID 1001)
- [ ] No nginx process running
- [ ] ChromaDB uses configurable path
- [ ] ONNX models download to configurable path
- [ ] Internal API calls use NEXTJS_URL environment variable

### Data Persistence
- [ ] Presentations saved to /app_data
- [ ] ChromaDB data persists in /app_data/chroma
- [ ] Uploads stored in /app_data/uploads
- [ ] Data survives container restart

### API Integration
- [ ] LLM provider works (OpenAI/Google/Anthropic)
- [ ] Image generation works
- [ ] Can export as PPTX
- [ ] Can export as PDF

### Security
- [ ] No privileged operations required
- [ ] File permissions work with non-root user
- [ ] No errors related to port 80 or nginx

## Troubleshooting

### Issue: "Permission denied" errors

**Solution:**
```bash
# Ensure data directory has correct permissions
chmod -R 775 ./test_data
# Or for Docker
sudo chown -R 1001:1001 ./test_data
```

### Issue: "Cannot bind to port"

**Solution:**
```bash
# Check if ports are already in use
lsof -i :3000
lsof -i :8000
lsof -i :8001

# Kill processes using the ports
kill -9 <PID>
```

### Issue: "Module not found" errors

**Solution:**
```bash
# Reinstall dependencies
source venv/bin/activate
pip install --upgrade -r requirements.txt  # if exists
# Or reinstall manually as shown in Step 2
```

### Issue: ChromaDB initialization fails

**Solution:**
```bash
# Clear ChromaDB data and restart
rm -rf app_data/chroma
mkdir -p app_data/chroma/models

# Restart the application
```

### Issue: Next.js build fails

**Solution:**
```bash
cd servers/nextjs
rm -rf .next node_modules
npm install
npm run build
```

## Cleanup

### Docker Cleanup
```bash
# Stop and remove containers
docker stop presenton-test
docker rm presenton-test

# Remove test image
docker rmi presenton:test

# Clean up test data
rm -rf ./test_data
```

### Development Cleanup
```bash
# Deactivate virtual environment
deactivate

# Remove virtual environment
rm -rf venv

# Clean up data
rm -rf app_data
rm -rf /tmp/presenton

# Remove .env file
rm .env
```

## Next Steps

Once local testing is successful:

1. ✅ Commit changes to `feature/openshift` branch
2. ✅ Push to container registry
3. ✅ Deploy to OpenShift using `openshift/README.md`
4. ✅ Test in OpenShift environment

## Support

If you encounter issues during local testing:
1. Check the logs for error messages
2. Verify all environment variables are set correctly
3. Ensure all dependencies are installed
4. Review the troubleshooting section above
5. Check `OPENSHIFT_CHANGES.md` for details on what was changed