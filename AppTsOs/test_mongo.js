const mongoose = require('mongoose');
const uri = 'mongodb+srv://brik3391_db_user:vCmh7gDbW1GGV3wI@s9e1zvd.mongodb.net/trasteos_mvp?retryWrites=true&w=majority&appName=Cluster0';
mongoose.connect(uri)
  .then(() => {
    console.log("SUCCESS!");
    process.exit(0);
  })
  .catch(err => {
    console.error("FAIL:", err.message);
    process.exit(1);
  });
