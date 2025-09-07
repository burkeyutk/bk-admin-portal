# BK Admin Portal API

A bare bones Express.js API designed for AWS Lambda deployment using serverless-express.

## Project Structure

```
api/
├── index.ts                  # Main Express application with Lambda handler
├── routes/                   # Route modules
│   ├── panelists.ts         # Panelist API routes
│   ├── projects.ts          # Project API routes
│   ├── reports.ts           # Report API routes
│   └── authentication.ts   # Authentication API routes
├── package.json             # API-specific dependencies
├── tsconfig.json            # TypeScript configuration
└── README.md                # This file
```

## Features

- **Express.js** framework
- **AWS Lambda** compatible using `@codegenie/serverless-express`
- **TypeScript** support
- **Security** middleware (helmet, cors)
- **Compression** for better performance
- **Error handling** middleware
- **Health check** endpoint
- **Example API routes** for users

## API Endpoints

### Core Endpoints
- `GET /health` - Health check endpoint
- `GET /api/status` - API status and version info

### Panelists Management
- `GET /api/panelists` - Get all panelists
- `GET /api/panelists/:id` - Get panelist by ID
- `POST /api/panelists` - Create new panelist
- `PUT /api/panelists/:id` - Update panelist
- `DELETE /api/panelists/:id` - Delete panelist

### Projects Management
- `GET /api/projects` - Get all projects
- `GET /api/projects/:id` - Get project by ID
- `POST /api/projects` - Create new project
- `PUT /api/projects/:id` - Update project
- `DELETE /api/projects/:id` - Delete project
- `GET /api/projects/:id/panelists` - Get panelists for a project

### Reports Management
- `GET /api/reports` - Get all reports
- `GET /api/reports/:id` - Get report by ID
- `POST /api/reports` - Generate new report
- `GET /api/reports/:id/download` - Download report
- `GET /api/reports/:id/file` - Get report file
- `DELETE /api/reports/:id` - Delete report
- `GET /api/reports/project/:projectId` - Get reports for a project

### Authentication
- `POST /api/auth/login` - User login
- `POST /api/auth/register` - User registration
- `POST /api/auth/logout` - User logout
- `GET /api/auth/me` - Get current user profile
- `PUT /api/auth/profile` - Update user profile
- `POST /api/auth/change-password` - Change password
- `POST /api/auth/forgot-password` - Forgot password
- `POST /api/auth/reset-password` - Reset password

## Development

### Prerequisites

- Node.js 18+
- npm or yarn

### Setup

1. Install dependencies:
```bash
cd api
npm install
```

2. Build the project:
```bash
npm run build
```

3. Run locally:
```bash
npm start
```

The API will be available at `http://localhost:3001`

### Development Mode

For development with auto-rebuild:
```bash
npm run dev
```

## AWS Lambda Deployment

### Prerequisites

- AWS CLI configured
- Serverless Framework or AWS SAM

### Using Serverless Framework

1. Install Serverless Framework globally:
```bash
npm install -g serverless
```

2. Create a `serverless.yml` file in the api directory:
```yaml
service: bk-admin-api

provider:
  name: aws
  runtime: nodejs22.x
  region: us-east-1
  stage: ${opt:stage, 'dev'}

functions:
  api:
    handler: dist/index.handler
    events:
      - http:
          path: /{proxy+}
          method: ANY
          cors: true
      - http:
          path: /
          method: ANY
          cors: true

package:
  patterns:
    - '!node_modules/**'
    - '!src/**'
    - '!*.md'
    - '!tsconfig.json'
```

3. Deploy:
```bash
serverless deploy
```

### Using AWS SAM

1. Create a `template.yaml` file in the api directory:
```yaml
AWSTemplateFormatVersion: '2010-09-09'
Transform: AWS::Serverless-2016-10-31

Globals:
  Function:
    Timeout: 30
    Runtime: nodejs18.x

Resources:
  ApiFunction:
    Type: AWS::Serverless::Function
    Properties:
      CodeUri: dist/
      Handler: index.handler
      Events:
        Api:
          Type: Api
          Properties:
            Path: /{proxy+}
            Method: ANY
        RootApi:
          Type: Api
          Properties:
            Path: /
            Method: ANY
```

2. Build and deploy:
```bash
sam build
sam deploy --guided
```

## Environment Variables

The API supports the following environment variables:

- `NODE_ENV` - Environment (development, production)
- `PORT` - Port for local development (default: 3001)

## Error Handling

The API includes comprehensive error handling:

- **400** - Bad Request (missing required fields)
- **404** - Not Found (route not found)
- **500** - Internal Server Error (server errors)

## Security

- **Helmet** - Security headers
- **CORS** - Cross-origin resource sharing
- **Input validation** - Basic request validation
- **Error sanitization** - Sensitive error details hidden in production
