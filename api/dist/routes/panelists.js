import { Router } from 'express';
const router = Router();
// GET /api/panelists - Get all panelists
router.get('/', (req, res) => {
    res.json({
        panelists: [
            {
                id: 1,
                name: 'Dr. Sarah Johnson',
                email: 'sarah.johnson@example.com',
                expertise: 'Market Research',
                status: 'active',
                joinedDate: '2023-01-15'
            },
            {
                id: 2,
                name: 'Michael Chen',
                email: 'michael.chen@example.com',
                expertise: 'Consumer Behavior',
                status: 'active',
                joinedDate: '2023-02-20'
            }
        ]
    });
});
// GET /api/panelists/:id - Get panelist by ID
router.get('/:id', (req, res) => {
    const { id } = req.params;
    res.json({
        panelist: {
            id: parseInt(id),
            name: 'Dr. Sarah Johnson',
            email: 'sarah.johnson@example.com',
            expertise: 'Market Research',
            status: 'active',
            joinedDate: '2023-01-15',
            projects: [1, 2, 3],
            totalSurveys: 45,
            averageRating: 4.8
        }
    });
});
// POST /api/panelists - Create new panelist
router.post('/', (req, res) => {
    const { name, email, expertise } = req.body;
    if (!name || !email || !expertise) {
        return res.status(400).json({
            error: 'Name, email, and expertise are required'
        });
    }
    res.status(201).json({
        message: 'Panelist created successfully',
        panelist: {
            id: Math.floor(Math.random() * 1000),
            name,
            email,
            expertise,
            status: 'active',
            joinedDate: new Date().toISOString().split('T')[0]
        }
    });
});
// PUT /api/panelists/:id - Update panelist
router.put('/:id', (req, res) => {
    const { id } = req.params;
    const { name, email, expertise, status } = req.body;
    res.json({
        message: 'Panelist updated successfully',
        panelist: {
            id: parseInt(id),
            name: name || 'Dr. Sarah Johnson',
            email: email || 'sarah.johnson@example.com',
            expertise: expertise || 'Market Research',
            status: status || 'active'
        }
    });
});
// DELETE /api/panelists/:id - Delete panelist
router.delete('/:id', (req, res) => {
    const { id } = req.params;
    res.json({
        message: `Panelist ${id} deleted successfully`
    });
});
export default router;
//# sourceMappingURL=panelists.js.map